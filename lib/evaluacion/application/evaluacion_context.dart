import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lensys/evaluacion/domain/models/empresa.dart';

/// Empresa seleccionada y datos de navegación que usa el menú lateral.
class EvaluacionContextState {
  const EvaluacionContextState({
    this.empresaActual,
    this.asociadoId = '',
    this.dimension = '',
  });

  final Empresa? empresaActual;
  final String asociadoId;
  final String dimension;
}

class EvaluacionContextNotifier extends Notifier<EvaluacionContextState> {
  @override
  EvaluacionContextState build() => const EvaluacionContextState();

  void seleccionarEmpresa(Empresa? empresa) {
    state = EvaluacionContextState(
      empresaActual: empresa,
      asociadoId: state.asociadoId,
      dimension: state.dimension,
    );
  }
}

final evaluacionContextProvider =
    NotifierProvider<EvaluacionContextNotifier, EvaluacionContextState>(
      EvaluacionContextNotifier.new,
    );
