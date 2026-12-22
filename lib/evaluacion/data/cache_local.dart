import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Copias locales de lo último que se leyó del servidor, para mostrarlas
/// sin conexión.
class CacheLocal {
  static const _prefijo = 'cache_offline_';

  Future<void> guardarLista(String clave, List<Map<String, dynamic>> filas) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('$_prefijo$clave', jsonEncode(filas));
  }

  /// Todas las listas cuya clave empieza con [prefijo], unidas.
  Future<List<Map<String, dynamic>>> leerConPrefijo(String prefijo) async {
    final prefs = await SharedPreferences.getInstance();
    final r = <Map<String, dynamic>>[];
    for (final k in prefs.getKeys()) {
      if (k.startsWith('$_prefijo$prefijo')) {
        r.addAll(await leerLista(k.substring(_prefijo.length)));
      }
    }
    return r;
  }

  /// Lista guardada, o vacía si nunca se descargó.
  Future<List<Map<String, dynamic>>> leerLista(String clave) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('$_prefijo$clave');
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
    } catch (_) {
      return [];
    }
  }
}
