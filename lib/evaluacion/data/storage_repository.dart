import 'dart:io';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

/// Archivos en Supabase Storage (evidencias y reportes).
class StorageRepository {
  StorageRepository([SupabaseClient? client])
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  /// Sube bytes al bucket indicado.
  Future<void> uploadFile({
    required String bucket,
    required String path,
    required Uint8List bytes,
    String contentType = 'application/octet-stream',
  }) async {
    await _client.storage
        .from(bucket)
        .uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: contentType),
        );
  }

  /// URL pública; lanza si sale vacía.
  String getPublicUrl({required String bucket, required String path}) {
    final res = _client.storage.from(bucket).getPublicUrl(path);
    if (res.isEmpty) {
      throw Exception('No se pudo generar la URL pública para $path');
    }
    return res;
  }

  /// Reportes del bucket `reportes` cuyo nombre contiene [prefijo].
  Future<List<Map<String, dynamic>>> listarReportes(String prefijo) async {
    final response = await _client.storage
        .from('reportes')
        .list(path: '', searchOptions: SearchOptions(search: prefijo));

    return response.map((f) {
      final url = _client.storage.from('reportes').getPublicUrl(f.name);
      return {'name': f.name, 'url': url};
    }).toList();
  }

  /// Reemplaza (borra y sube) un reporte en `reportes` y devuelve su URL.
  Future<String> reemplazarReporte(String fileName, File file) async {
    await _client.storage.from('reportes').remove([fileName]);
    await _client.storage.from('reportes').upload(fileName, file);
    return _client.storage.from('reportes').getPublicUrl(fileName);
  }

  /// Sube (upsert) bytes al bucket `reportes`.
  Future<void> subirReporteBinario(String fileName, Uint8List bytes) async {
    await _client.storage
        .from('reportes')
        .uploadBinary(
          fileName,
          bytes,
          fileOptions: const FileOptions(upsert: true),
        );
  }
}
