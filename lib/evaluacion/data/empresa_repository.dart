import 'package:lensys/evaluacion/data/cache_local.dart';
import 'package:lensys/evaluacion/data/conexion.dart';
import 'package:lensys/evaluacion/domain/models/empresa.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Acceso a la tabla `empresas`.
class EmpresaRepository {
  EmpresaRepository([SupabaseClient? client])
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  static const _claveCache = 'empresas';

  /// Empresas del servidor; sin conexión, la última lista descargada.
  Future<List<Empresa>> getEmpresas() async {
    List<Map<String, dynamic>> filas;
    try {
      filas = List<Map<String, dynamic>>.from(
        await _client.from('empresas').select().timeout(tiempoMaximoServidor),
      );
      await CacheLocal().guardarLista(_claveCache, filas);
    } catch (e) {
      if (!esErrorDeConexion(e)) rethrow;
      filas = await CacheLocal().leerLista(_claveCache);
    }
    return filas.map(Empresa.fromMap).toList();
  }

  Future<void> addEmpresa(Empresa empresa) async {
    await _client.from('empresas').insert(empresa.toMap());
  }

  Future<void> updateEmpresa(String id, Empresa empresa) async {
    await _client.from('empresas').update(empresa.toMap()).eq('id', id);
  }

  Future<void> deleteEmpresa(String id) async {
    await _client.from('empresas').delete().eq('id', id);
  }
}
