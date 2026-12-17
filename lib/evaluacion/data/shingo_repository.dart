import 'dart:convert';
import 'dart:io';

import 'package:lensys/evaluacion/domain/models/shingo_result_data.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

/// Hojas de resultados Shingo (tabla `shingo_hojas`) y sus evidencias
/// (buckets `evidencias_shingo` y `shingo_report`).
class ShingoRepository {
  ShingoRepository([SupabaseClient? client])
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  /// Borra las hojas de la evaluación y vuelve a insertar [tabla], subiendo
  /// las imágenes a `evidencias_shingo`.
  Future<void> reemplazarHojas({
    required String empresaId,
    required String evaluacionId,
    required Map<String, ShingoResultData> tabla,
  }) async {
    final uuid = const Uuid();

    try {
      await _client
          .from('shingo_hojas')
          .delete()
          .eq('empresa_id', empresaId)
          .eq('evaluacion_id', evaluacionId);
    } catch (_) {}

    final List<Map<String, dynamic>> inserts = [];

    Future<String?> uploadImage(File? img) async {
      if (img == null) return null;
      try {
        final fileName = img.uri.pathSegments.last;
        final safe = Uri.encodeComponent(fileName);
        final path = '$empresaId/$evaluacionId/shingo/${uuid.v4()}_$safe';
        await _client.storage
            .from('evidencias_shingo')
            .upload(path, img, fileOptions: const FileOptions(upsert: true));
        try {
          final publicUrl = _client.storage
              .from('evidencias_shingo')
              .getPublicUrl(path);
          if (publicUrl.isNotEmpty) return publicUrl;
        } catch (_) {}
        try {
          final signed = await _client.storage
              .from('evidencias_shingo')
              .createSignedUrl(path, 60 * 60);
          if (signed.isNotEmpty) return signed;
        } catch (_) {}
      } catch (_) {}
      return null;
    }

    for (final entry in tabla.entries) {
      final categoria = entry.key;
      final hoja = entry.value;

      final mainImageUrl = await uploadImage(hoja.imagen);

      inserts.add({
        'id': const Uuid().v4(),
        'empresa_id': empresaId,
        'evaluacion_id': evaluacionId,
        'categoria': categoria,
        'subcategoria': null,
        'calificacion': hoja.calificacion,
        'campos': hoja.toJson(),
        'imagen_url': mainImageUrl,
        'created_at': DateTime.now().toIso8601String(),
      });

      for (final sub in hoja.subcategorias.entries) {
        final subName = sub.key;
        final subData = sub.value;
        final subImageUrl = await uploadImage(subData.imagen);
        inserts.add({
          'id': const Uuid().v4(),
          'empresa_id': empresaId,
          'evaluacion_id': evaluacionId,
          'categoria': categoria,
          'subcategoria': subName,
          'calificacion': subData.calificacion,
          'campos': subData.toJson(),
          'imagen_url': subImageUrl,
          'created_at': DateTime.now().toIso8601String(),
        });
      }
    }

    if (inserts.isNotEmpty) {
      await _client.from('shingo_hojas').insert(inserts);
    }
  }

  /// Lee las hojas de la evaluación y las arma por categoría.
  Future<Map<String, ShingoResultData>> cargarHojas({
    required String empresaId,
    required String evaluacionId,
  }) async {
    final resp = await _client
        .from('shingo_hojas')
        .select()
        .eq('empresa_id', empresaId)
        .eq('evaluacion_id', evaluacionId);
    final rows = List<Map<String, dynamic>>.from(resp as List);
    final Map<String, ShingoResultData> newTabla = {};
    for (final row in rows) {
      final categoria = row['categoria']?.toString() ?? 'Sin categoría';
      final subcategoria = row['subcategoria'] as String?;
      final calif = (row['calificacion'] ?? 0) as int;
      final camposRaw = row['campos'];
      Map<String, String> campos = {};

      if (camposRaw is Map) {
        campos = Map<String, String>.from(
          camposRaw.map(
            (k, v) => MapEntry(k.toString(), v?.toString() ?? ''),
          ),
        );
      } else if (camposRaw is String) {
        try {
          final decoded = jsonDecode(camposRaw) as Map<String, dynamic>;
          campos = decoded.map(
            (k, v) => MapEntry(k.toString(), v?.toString() ?? ''),
          );
        } catch (_) {}
      }

      final imagenUrl = row['imagen_url'] as String?;
      if (imagenUrl != null && imagenUrl.isNotEmpty) {
        campos['imagen_url'] = imagenUrl;
      }

      final parent = newTabla.putIfAbsent(
        categoria,
        () => ShingoResultData(
          campos: campos,
          calificacion: calif,
          subcategorias: {},
        ),
      );

      if (subcategoria != null && subcategoria.isNotEmpty) {
        parent.subcategorias[subcategoria] = ShingoResultData(
          campos: campos,
          calificacion: calif,
        );
      } else {
        parent.campos = campos;
        parent.calificacion = calif;
      }
    }
    return newTabla;
  }

  /// Sube la imagen a `evidencias_shingo` (o a `shingo_report` si falla) y
  /// devuelve su URL pública, o null.
  Future<String?> _subirImagenReporte(File imagen, String fileName) async {
    final bytes = await imagen.readAsBytes();
    try {
      await _client.storage
          .from('evidencias_shingo')
          .uploadBinary(
            fileName,
            bytes,
            fileOptions: const FileOptions(upsert: true),
          );
      return _client.storage.from('evidencias_shingo').getPublicUrl(fileName);
    } catch (_) {
      try {
        await _client.storage
            .from('shingo_report')
            .uploadBinary(
              fileName,
              bytes,
              fileOptions: const FileOptions(upsert: true),
            );
        return _client.storage.from('shingo_report').getPublicUrl(fileName);
      } catch (_) {}
    }
    return null;
  }

  /// Inserta (sin borrar las previas) las hojas de [tabla] con sus imágenes,
  /// como lo hace el reporte PDF Shingo.
  Future<void> registrarHojasDeReporte({
    required Map<String, ShingoResultData> tabla,
    required String evaluacionId,
    required String empresaId,
  }) async {
    for (final entry in tabla.entries) {
      final tituloCategoria = entry.key;
      final dataCategoria = entry.value;

      String? imagenUrl;
      if (dataCategoria.imagen != null) {
        final fileName =
            '${empresaId}_${evaluacionId}_${tituloCategoria}_${DateTime.now().millisecondsSinceEpoch}.png';
        imagenUrl = await _subirImagenReporte(dataCategoria.imagen!, fileName);
      }

      await _client.from('shingo_hojas').insert({
        'empresa_id': empresaId,
        'evaluacion_id': evaluacionId,
        'categoria': tituloCategoria,
        'subcategoria': null,
        'calificacion': dataCategoria.calificacion,
        'campos': dataCategoria.campos,
        'imagen_url': imagenUrl,
        'created_at': DateTime.now().toIso8601String(),
      });

      for (final subEntry in dataCategoria.subcategorias.entries) {
        final subTitulo = subEntry.key;
        final subData = subEntry.value;
        String? subImgUrl;

        if (subData.imagen != null) {
          final subFileName =
              '${empresaId}_${evaluacionId}_sub_${subTitulo}_${DateTime.now().millisecondsSinceEpoch}.png';
          subImgUrl = await _subirImagenReporte(subData.imagen!, subFileName);
        }

        await _client.from('shingo_hojas').insert({
          'empresa_id': empresaId,
          'evaluacion_id': evaluacionId,
          'categoria': tituloCategoria,
          'subcategoria': subTitulo,
          'calificacion': subData.calificacion,
          'campos': subData.campos,
          'imagen_url': subImgUrl,
          'created_at': DateTime.now().toIso8601String(),
        });
      }
    }
  }
}
