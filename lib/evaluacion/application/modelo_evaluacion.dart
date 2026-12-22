import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lensys/evaluacion/data/modelo_evaluacion_repository.dart';
import 'package:lensys/evaluacion/domain/modelo_evaluacion.dart';

export 'package:lensys/evaluacion/data/modelo_evaluacion_repository.dart'
    show SeleccionModelo, LecturaSeleccion;
export 'package:lensys/evaluacion/domain/modelo_evaluacion.dart';

final modeloEvaluacionRepositoryProvider = Provider<ModeloEvaluacionRepository>(
  (ref) => ModeloEvaluacionRepository(),
);

/// Evaluación elegida para la empresa, leída de Supabase (o de la copia del
/// dispositivo sin conexión). La pantalla de dimensiones la invalida al
/// abrirse para ver siempre la elección vigente.
final seleccionModeloProvider = FutureProvider.family<LecturaSeleccion, String>(
  (ref, empresaId) =>
      ref.read(modeloEvaluacionRepositoryProvider).seleccion(empresaId),
);

/// Modelo con el que se evalúa la empresa: siempre el estándar de Shingo.
final modeloEvaluacionProvider = FutureProvider.family<
  ModeloEvaluacion,
  String
>((ref, empresaId) async {
  // La estructura del Modelo Shingo es fija: siempre la evaluación
  // estándar. Lo específico de cada empresa lo aporta el prereporte con IA.
  return ref.read(modeloEvaluacionRepositoryProvider).estandar();
});

/// Elegir o cambiar la evaluación de una empresa.
class ModeloEvaluacionService {
  ModeloEvaluacionService(this._ref);

  final Ref _ref;

  ModeloEvaluacionRepository get _repo =>
      _ref.read(modeloEvaluacionRepositoryProvider);

  /// Usa la evaluación estándar para todos los usuarios de la empresa.
  /// Requiere conexión: si no se puede guardar en Supabase lanza el error.
  Future<void> usarEstandar(String empresaId) =>
      _guardar(empresaId, const SeleccionModelo.estandar());

  /// Valida el JSON y lo usa como evaluación de la empresa para todos los
  /// usuarios.
  ///
  /// Lanza [FormatException] con un mensaje para el usuario si el archivo
  /// no es JSON o no tiene la estructura esperada, y el error de Supabase si
  /// no se pudo guardar (en ese caso no cambia nada).
  Future<ModeloEvaluacion> usarPersonalizado(
    String empresaId, {
    required String contenido,
    required String archivo,
  }) async {
    final Object? json;
    try {
      json = jsonDecode(contenido);
    } on FormatException catch (e) {
      throw FormatException('El archivo no es un JSON válido: ${e.message}');
    }
    final modelo = ModeloPersonalizadoParser.parse(json);
    await _guardar(
      empresaId,
      SeleccionModelo.personalizado(json: json, archivo: archivo),
    );
    return modelo;
  }

  Future<void> _guardar(String empresaId, SeleccionModelo s) async {
    await _repo.guardar(empresaId, s);
    _ref.invalidate(seleccionModeloProvider(empresaId));
    _ref.invalidate(modeloEvaluacionProvider(empresaId));
  }
}

final modeloEvaluacionServiceProvider = Provider<ModeloEvaluacionService>(
  ModeloEvaluacionService.new,
);
