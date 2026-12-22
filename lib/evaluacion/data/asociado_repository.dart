import 'package:lensys/evaluacion/data/cache_local.dart';
import 'package:lensys/evaluacion/data/calificacion_repository.dart';
import 'package:lensys/evaluacion/data/cola_sincronizacion.dart';
import 'package:lensys/evaluacion/data/conexion.dart';
import 'package:lensys/evaluacion/domain/models/asociado.dart';
import 'package:lensys/evaluacion/domain/scoring_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Acceso a la tabla `asociados` (la muestra de empleados evaluados).
/// Funciona sin conexión: lee la copia local y encola los asociados nuevos.
class AsociadoRepository {
  AsociadoRepository({
    SupabaseClient? client,
    ColaSincronizacion? cola,
    CacheLocal? cache,
    CalificacionRepository? calificaciones,
  }) : _clientOverride = client,
       _cola = cola ?? ColaSincronizacion(),
       _cache = cache ?? CacheLocal(),
       _calificaciones = calificaciones ?? CalificacionRepository();

  final SupabaseClient? _clientOverride;
  final ColaSincronizacion _cola;
  final CacheLocal _cache;
  final CalificacionRepository _calificaciones;

  SupabaseClient get _client => _clientOverride ?? Supabase.instance.client;

  static String _claveEmpresa(String id) => 'asociados_empresa_$id';

  Future<List<Asociado>> getAsociadosPorEmpresa(String empresaId) async {
    List<Map<String, dynamic>> filas;
    try {
      filas = List<Map<String, dynamic>>.from(
        await _client
            .from('asociados')
            .select()
            .eq('empresa_id', empresaId)
            .timeout(tiempoMaximoServidor),
      );
      await _cache.guardarLista(_claveEmpresa(empresaId), filas);
    } catch (e) {
      if (!esErrorDeConexion(e)) rethrow;
      filas = await _cache.leerLista(_claveEmpresa(empresaId));
    }

    final pendientes = [
      for (final p in await _cola.asociados())
        if (p['empresa_id'] == empresaId) ColaSincronizacion.limpia(p),
    ];
    final ids = {for (final p in pendientes) p['id']};
    return [
      ...filas.where((f) => !ids.contains(f['id'])),
      ...pendientes,
    ].map(Asociado.fromMap).toList();
  }

  /// Inserta un asociado nuevo (incluye `dimension_id`). Devuelve true si
  /// quedó en el servidor y false si se guardó para subirlo después.
  Future<bool> crearAsociado({
    required String id,
    required String nombre,
    required String puesto,
    required String cargo,
    required String empresaId,
    required String dimensionId,
    required int antiguedad,
  }) async {
    final fila = {
      'id': id,
      'nombre': nombre,
      'puesto': puesto,
      'cargo': cargo,
      'empresa_id': empresaId,
      'dimension_id': dimensionId,
      'antiguedad': antiguedad,
    };
    try {
      await _subir(fila);
      return true;
    } catch (e) {
      if (!esErrorDeConexion(e)) rethrow;
      await _cola.ponerAsociado(fila);
      return false;
    }
  }

  Future<void> _subir(Map<String, dynamic> fila) async {
    await _client
        .from('asociados')
        .upsert(ColaSincronizacion.limpia(fila), onConflict: 'id')
        .timeout(tiempoMaximoServidor);
    final clave = _claveEmpresa('${fila['empresa_id']}');
    final copia = await _cache.leerLista(clave)
      ..removeWhere((f) => f['id'] == fila['id'])
      ..add(ColaSincronizacion.limpia(fila));
    await _cache.guardarLista(clave, copia);
  }

  /// Sube los asociados creados sin conexión. Se detiene si no hay
  /// conexión. Devuelve cuántos se subieron.
  Future<int> subirPendientes() async {
    var subidos = 0;
    for (final p in await _cola.asociados()) {
      final id = '${p['id']}';
      try {
        await _subir(p);
        await _cola.quitarAsociado(id);
        subidos++;
      } catch (e) {
        if (esErrorDeConexion(e)) break;
        await _cola.errorAsociado(id, e.toString());
      }
    }
    return subidos;
  }

  /// Fracción (0..1+) de comportamientos de la dimensión ya calificados
  /// para un asociado (también sin conexión).
  Future<double> obtenerProgresoAsociado({
    required String evaluacionId,
    required String asociadoId,
    required String dimensionId,
    int? totalComportamientos,
  }) async {
    final n = await _calificaciones.contar(
      empresaId: evaluacionId,
      dimensionId: dimensionId,
      asociadoId: asociadoId,
    );
    return ScoringService.progresoDimension(
      n,
      dimensionId,
      totalComportamientos: totalComportamientos,
    );
  }
}
