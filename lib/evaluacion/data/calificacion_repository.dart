import 'package:lensys/evaluacion/domain/models/calificacion.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Acceso a la tabla `calificaciones`.
class CalificacionRepository {
  CalificacionRepository([SupabaseClient? client])
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  Future<List<Calificacion>> getCalificacionesPorAsociado(
    String idAsociado,
  ) async {
    final response = await _client
        .from('calificaciones')
        .select()
        .eq('id_asociado', idAsociado);
    return (response as List).map((e) => Calificacion.fromMap(e)).toList();
  }

  /// Calificación del asociado para ese comportamiento, empresa y dimensión.
  Future<Calificacion?> getCalificacionExistente({
    required String idAsociado,
    required String idEmpresa,
    required int idDimension,
    required String comportamiento,
  }) async {
    final lista = await getCalificacionesPorAsociado(idAsociado);
    return lista.cast<Calificacion?>().firstWhere(
      (c) =>
          c != null &&
          c.idEmpresa == idEmpresa &&
          c.idDimension == idDimension &&
          c.comportamiento == comportamiento,
      orElse: () => null,
    );
  }

  Future<void> addCalificacion(Calificacion calificacion) async {
    if (calificacion.id.isEmpty) {
      throw Exception("ID de calificación vacío");
    }
    if (calificacion.idAsociado.isEmpty) {
      throw Exception("ID de asociado vacío");
    }
    if (calificacion.idEmpresa.isEmpty) {
      throw Exception("ID de empresa vacío");
    }
    if (calificacion.idDimension == 0) {
      throw Exception("ID de dimensión vacío");
    }
    await _client.from('calificaciones').insert(calificacion.toMap());
  }

  /// Actualiza puntaje, observaciones, sistemas, evidencia y fecha.
  Future<void> updateCalificacionFull(Calificacion calificacion) async {
    final dataToUpdate = {
      'puntaje': calificacion.puntaje,
      'observaciones': calificacion.observaciones,
      'sistemas': calificacion.sistemas,
      'evidencia_url': calificacion.evidenciaUrl,
      'fecha_evaluacion': calificacion.fechaEvaluacion.toIso8601String(),
    };

    await _client
        .from('calificaciones')
        .update(dataToUpdate)
        .eq('id', calificacion.id);
  }

  /// Todas las filas de calificaciones de una empresa (crudas).
  Future<List<Map<String, dynamic>>> obtenerFilasPorEmpresa(
    String empresaId,
  ) async {
    final response = await _client
        .from('calificaciones')
        .select()
        .eq('id_empresa', empresaId);
    return List<Map<String, dynamic>>.from(response);
  }

  /// Stream realtime de las calificaciones de una empresa.
  Stream<List<Map<String, dynamic>>> streamPorEmpresa(String empresaId) {
    return _client
        .from('calificaciones')
        .stream(primaryKey: ['id'])
        .eq('id_empresa', empresaId);
  }
}
