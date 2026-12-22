import 'package:lensys/evaluacion/data/cache_local.dart';
import 'package:lensys/evaluacion/data/conexion.dart';
import 'package:lensys/evaluacion/domain/shingo_catalogo.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Catálogo editable de la tabla `sistemas_asociados`.
class SistemasAsociadosRepository {
  SistemasAsociadosRepository([SupabaseClient? client])
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  static const _claveCache = 'sistemas_asociados';

  /// Catálogo del servidor; sin conexión, la última copia descargada (o,
  /// si nunca se descargó, los sistemas del modelo Shingo para poder
  /// calificar igualmente). Editar el catálogo sí requiere conexión.
  Future<List<Map<String, dynamic>>> listar() async {
    try {
      final filas = List<Map<String, dynamic>>.from(
        await _client
            .from('sistemas_asociados')
            .select()
            .timeout(tiempoMaximoServidor),
      );
      await CacheLocal().guardarLista(_claveCache, filas);
      return filas;
    } catch (e) {
      if (!esErrorDeConexion(e)) rethrow;
      final copia = await CacheLocal().leerLista(_claveCache);
      if (copia.isNotEmpty) return copia;
      return [
        for (var i = 0; i < ShingoCatalogo.sistemas.length; i++)
          {'id': -(i + 1), 'nombre': ShingoCatalogo.sistemas[i]},
      ];
    }
  }

  Future<Map<String, dynamic>> agregar(String nombre) {
    return _client
        .from('sistemas_asociados')
        .insert({'nombre': nombre})
        .select()
        .single();
  }

  Future<void> eliminar(int id) async {
    await _client.from('sistemas_asociados').delete().eq('id', id);
  }

  Future<Map<String, dynamic>> editar(int id, String nuevoNombre) {
    return _client
        .from('sistemas_asociados')
        .update({'nombre': nuevoNombre})
        .eq('id', id)
        .select()
        .single();
  }
}
