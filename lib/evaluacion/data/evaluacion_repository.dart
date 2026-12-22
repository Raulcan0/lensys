import 'package:lensys/evaluacion/data/calificacion_repository.dart';
import 'package:lensys/evaluacion/data/conexion.dart';
import 'package:lensys/evaluacion/domain/scoring_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Acceso a la tabla `evaluaciones` y al progreso por dimensión.
class EvaluacionRepository {
  EvaluacionRepository({
    SupabaseClient? client,
    CalificacionRepository? calificaciones,
  }) : _clientOverride = client,
       _calificaciones = calificaciones ?? CalificacionRepository();

  final SupabaseClient? _clientOverride;
  final CalificacionRepository _calificaciones;

  SupabaseClient get _client => _clientOverride ?? Supabase.instance.client;

  /// Marca la evaluación como borrador. Sin conexión no hace nada: el
  /// progreso ya queda guardado en el dispositivo.
  Future<void> guardarEvaluacionDraft(String evaluacionId) async {
    try {
      await _client
          .from('evaluaciones')
          .update({'finalizada': false})
          .eq('id', evaluacionId)
          .timeout(tiempoMaximoServidor);
    } catch (e) {
      if (!esErrorDeConexion(e)) rethrow;
    }
  }

  /// Fracción de comportamientos calificados de la dimensión en la empresa
  /// (también sin conexión, con la copia local). Devuelve 0.0 si falla.
  Future<double> obtenerProgresoDimension(
    String empresaId,
    String dimensionId, {
    int? totalComportamientos,
  }) async {
    try {
      final n = await _calificaciones.contar(
        empresaId: empresaId,
        dimensionId: dimensionId,
      );
      return ScoringService.progresoDimension(
        n,
        dimensionId,
        totalComportamientos: totalComportamientos,
      );
    } catch (e) {
      return 0.0;
    }
  }
}
