import 'package:lensys/evaluacion/domain/models/asociado.dart';
import 'package:lensys/evaluacion/domain/scoring_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Acceso a la tabla `asociados` (la muestra de empleados evaluados).
class AsociadoRepository {
  AsociadoRepository([SupabaseClient? client])
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  Future<List<Asociado>> getAsociadosPorEmpresa(String empresaId) async {
    final response = await _client
        .from('asociados')
        .select()
        .eq('empresa_id', empresaId);
    return (response as List).map((e) => Asociado.fromMap(e)).toList();
  }

  /// Inserta un asociado nuevo con las columnas que usa la pantalla de
  /// asociados (incluye `dimension_id`).
  Future<void> crearAsociado({
    required String id,
    required String nombre,
    required String puesto,
    required String cargo,
    required String empresaId,
    required String dimensionId,
    required int antiguedad,
  }) async {
    await _client.from('asociados').insert({
      'id': id,
      'nombre': nombre,
      'puesto': puesto,
      'cargo': cargo,
      'empresa_id': empresaId,
      'dimension_id': dimensionId,
      'antiguedad': antiguedad,
    });
  }

  /// Fracción (0..1+) de comportamientos de la dimensión ya calificados
  /// para un asociado.
  Future<double> obtenerProgresoAsociado({
    required String evaluacionId,
    required String asociadoId,
    required String dimensionId,
  }) async {
    final response = await _client
        .from('calificaciones')
        .select('comportamiento')
        .eq('id_asociado', asociadoId)
        .eq('id_empresa', evaluacionId)
        .eq('id_dimension', int.tryParse(dimensionId) ?? -1);

    return ScoringService.progresoDimension(response.length, dimensionId);
  }
}
