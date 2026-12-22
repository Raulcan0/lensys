import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Cambios hechos sin conexión que faltan por subir a Supabase.
///
/// Se guarda en el dispositivo; cada elemento es la fila completa tal como
/// se insertará (upsert por `id`), así que reintentar es seguro.
class ColaSincronizacion {
  static const _clave = 'cola_sincronizacion_v1';

  /// Clave de la ruta local de una evidencia que falta subir.
  static const evidenciaLocal = '_evidencia_local';

  /// Último error del servidor al intentar subir el elemento.
  static const ultimoError = '_ultimo_error';

  /// Las operaciones se hacen una tras otra para que un guardado y una
  /// sincronización simultáneos no se pisen.
  static Future<void> _ultima = Future.value();

  static Future<T> _enSerie<T>(Future<T> Function() op) {
    final r = _ultima.then((_) => op());
    _ultima = r.then((_) {}, onError: (_) {});
    return r;
  }

  Future<Map<String, List<Map<String, dynamic>>>> _leer() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_clave);
    final vacia = {'asociados': <Map<String, dynamic>>[], 'calificaciones': <Map<String, dynamic>>[]};
    if (raw == null) return vacia;
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      return {
        for (final k in vacia.keys)
          k: [
            for (final e in (m[k] as List? ?? const []))
              Map<String, dynamic>.from(e as Map),
          ],
      };
    } catch (_) {
      return vacia;
    }
  }

  Future<void> _escribir(Map<String, List<Map<String, dynamic>>> cola) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_clave, jsonEncode(cola));
  }

  Future<List<Map<String, dynamic>>> _lista(String tipo) =>
      _enSerie(() async => (await _leer())[tipo]!);

  /// Agrega o reemplaza (mismo `id`) un elemento.
  Future<void> _poner(String tipo, Map<String, dynamic> fila) =>
      _enSerie(() async {
        final cola = await _leer();
        final lista = cola[tipo]!..removeWhere((f) => f['id'] == fila['id']);
        lista.add(fila);
        await _escribir(cola);
      });

  Future<void> _quitar(String tipo, String id) => _enSerie(() async {
    final cola = await _leer();
    cola[tipo]!.removeWhere((f) => f['id'] == id);
    await _escribir(cola);
  });

  Future<void> _marcarError(String tipo, String id, String error) =>
      _enSerie(() async {
        final cola = await _leer();
        for (final f in cola[tipo]!) {
          if (f['id'] == id) f[ultimoError] = error;
        }
        await _escribir(cola);
      });

  // Calificaciones -------------------------------------------------------

  Future<List<Map<String, dynamic>>> calificaciones() => _lista('calificaciones');
  Future<void> ponerCalificacion(Map<String, dynamic> fila) =>
      _poner('calificaciones', fila);
  Future<void> quitarCalificacion(String id) => _quitar('calificaciones', id);
  Future<void> errorCalificacion(String id, String error) =>
      _marcarError('calificaciones', id, error);

  // Asociados ------------------------------------------------------------

  Future<List<Map<String, dynamic>>> asociados() => _lista('asociados');
  Future<void> ponerAsociado(Map<String, dynamic> fila) =>
      _poner('asociados', fila);
  Future<void> quitarAsociado(String id) => _quitar('asociados', id);
  Future<void> errorAsociado(String id, String error) =>
      _marcarError('asociados', id, error);

  /// Total de cambios pendientes de subir.
  Future<int> total() => _enSerie(() async {
    final cola = await _leer();
    return cola.values.fold<int>(0, (s, l) => s + l.length);
  });

  /// Fila sin las claves internas de la cola (lista para Supabase).
  static Map<String, dynamic> limpia(Map<String, dynamic> fila) =>
      Map.of(fila)
        ..remove(evidenciaLocal)
        ..remove(ultimoError);
}
