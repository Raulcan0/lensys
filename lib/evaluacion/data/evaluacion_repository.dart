import 'package:lensys/evaluacion/domain/scoring_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Acceso a la tabla `evaluaciones` y al progreso por dimensión.
class EvaluacionRepository {
  EvaluacionRepository([SupabaseClient? client])
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  Future<void> guardarEvaluacionDraft(String evaluacionId) async {
    await _client
        .from('evaluaciones')
        .update({'finalizada': false})
        .eq('id', evaluacionId);
  }

  /// Fracción de comportamientos calificados de la dimensión en la empresa.
  /// Devuelve 0.0 si la consulta falla.
  Future<double> obtenerProgresoDimension(
    String empresaId,
    String dimensionId,
  ) async {
    try {
      final response = await _client
          .from('calificaciones')
          .select('comportamiento')
          .eq('id_empresa', empresaId)
          .eq('id_dimension', int.tryParse(dimensionId) ?? -1);

      return ScoringService.progresoDimension(
        (response as List).length,
        dimensionId,
      );
    } catch (e) {
      return 0.0;
    }
  }
}
