import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:lensys/evaluacion/domain/modelo_evaluacion.dart';
import 'package:lensys/evaluacion/domain/shingo_catalogo.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Evaluación elegida para una empresa: la estándar o un JSON personalizado.
class SeleccionModelo {
  const SeleccionModelo.estandar()
    : tipo = TipoModeloEvaluacion.estandar,
      json = null,
      archivo = null;

  const SeleccionModelo.personalizado({required this.json, this.archivo})
    : tipo = TipoModeloEvaluacion.personalizado;

  final TipoModeloEvaluacion tipo;

  /// JSON personalizado tal como se cargó (solo si es personalizado).
  final Object? json;

  /// Nombre del archivo cargado, para mostrarlo.
  final String? archivo;

  Map<String, dynamic> toMap() => {
    'tipo': tipo.name,
    if (json != null) 'modelo': json,
    if (archivo != null) 'archivo': archivo,
  };

  static SeleccionModelo? fromMap(
    Map<String, dynamic> m,
  ) => switch (m['tipo']) {
    'estandar' => const SeleccionModelo.estandar(),
    'personalizado' when m['modelo'] != null => SeleccionModelo.personalizado(
      json: m['modelo'],
      archivo: m['archivo']?.toString(),
    ),
    _ => null,
  };
}

/// Resultado de leer la evaluación de una empresa.
class LecturaSeleccion {
  const LecturaSeleccion(this.seleccion, {required this.sinConexion});

  /// Evaluación elegida, o null si nadie la ha elegido (o, sin conexión, si
  /// este dispositivo nunca la descargó).
  final SeleccionModelo? seleccion;

  /// true si no se pudo consultar Supabase y se usó la copia del dispositivo.
  final bool sinConexion;
}

/// Guarda qué evaluación usa cada empresa y carga la evaluación estándar.
///
/// Supabase es la única fuente: la elección vive en el bucket `reportes`,
/// en `modelos_evaluacion/<empresaId>.json`, y es la misma para todos los
/// usuarios. Cada dispositivo guarda una copia de lo último que descargó
/// para poder evaluar sin conexión; esa copia nunca se usa para elegir ni
/// para cambiar la evaluación.
class ModeloEvaluacionRepository {
  ModeloEvaluacionRepository({SupabaseClient? client, AssetBundle? bundle})
    : _clientOverride = client,
      _bundle = bundle ?? rootBundle;

  final SupabaseClient? _clientOverride;
  final AssetBundle _bundle;
  ModeloEvaluacion? _estandar;

  static const _bucket = 'reportes';
  static String _rutaRemota(String empresaId) =>
      'modelos_evaluacion/$empresaId.json';
  static String _claveLocal(String empresaId) => 'modelo_evaluacion_$empresaId';

  SupabaseClient get _client => _clientOverride ?? Supabase.instance.client;

  /// Modelo estándar (`assets/diagnostico/t1..t3.json`).
  Future<ModeloEvaluacion> estandar() async {
    final cache = _estandar;
    if (cache != null) return cache;
    final filas = <String, List<Map<String, dynamic>>>{};
    for (final d in ShingoCatalogo.dimensiones) {
      final texto = await _bundle.loadString(
        'assets/diagnostico/t${d.id}.json',
      );
      filas[d.id] = (json.decode(texto) as List).cast<Map<String, dynamic>>();
    }
    return _estandar = modeloEstandar(filas);
  }

  /// Lee la evaluación de la empresa desde Supabase y actualiza la copia
  /// del dispositivo. Sin conexión devuelve la copia (si existe).
  ///
  /// Lanza el error si Supabase responde con algo distinto a "no existe"
  /// (por ejemplo, falta de permisos en el bucket).
  Future<LecturaSeleccion> seleccion(String empresaId) async {
    final prefs = await SharedPreferences.getInstance();
    try {
      final bytes = await _client.storage
          .from(_bucket)
          .download(_rutaRemota(empresaId));
      final texto = utf8.decode(bytes);
      final s = _decodificar(texto);
      if (s != null) await prefs.setString(_claveLocal(empresaId), texto);
      return LecturaSeleccion(s, sinConexion: false);
    } on StorageException catch (e) {
      // Sin código HTTP = no hubo respuesta del servidor (sin conexión).
      if (int.tryParse(e.statusCode ?? '') == null) {
        return _copiaLocal(prefs, empresaId, e);
      }
      if (!_esNoEncontrado(e)) rethrow;
      // Nadie la ha elegido: una copia local sería de una elección que ya
      // no existe en el servidor.
      await prefs.remove(_claveLocal(empresaId));
      return const LecturaSeleccion(null, sinConexion: false);
    } catch (e) {
      return _copiaLocal(prefs, empresaId, e);
    }
  }

  LecturaSeleccion _copiaLocal(
    SharedPreferences prefs,
    String empresaId,
    Object error,
  ) {
    debugPrint('Sin conexión al leer el modelo de $empresaId: $error');
    final local = prefs.getString(_claveLocal(empresaId));
    return LecturaSeleccion(
      local == null ? null : _decodificar(local),
      sinConexion: true,
    );
  }

  /// Guarda la elección en Supabase (para todos los usuarios) y la copia
  /// en el dispositivo. Si no se puede guardar en Supabase lanza el error
  /// y no guarda nada, para que nadie quede con otra evaluación.
  Future<void> guardar(String empresaId, SeleccionModelo seleccion) async {
    final texto = jsonEncode(seleccion.toMap());
    await _client.storage
        .from(_bucket)
        .uploadBinary(
          _rutaRemota(empresaId),
          Uint8List.fromList(utf8.encode(texto)),
          fileOptions: const FileOptions(
            upsert: true,
            contentType: 'application/json',
            // Sin caché: los demás dispositivos deben ver el cambio al
            // volver a abrir la empresa.
            cacheControl: '0',
          ),
        );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_claveLocal(empresaId), texto);
  }

  static bool _esNoEncontrado(StorageException e) {
    final msg = e.message.toLowerCase();
    return e.statusCode == '404' ||
        msg.contains('not found') ||
        msg.contains('not_found') ||
        msg.contains('object not found');
  }

  static SeleccionModelo? _decodificar(String texto) {
    try {
      return SeleccionModelo.fromMap(
        (jsonDecode(texto) as Map).cast<String, dynamic>(),
      );
    } catch (_) {
      return null;
    }
  }
}
