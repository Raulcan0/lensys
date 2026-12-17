import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lensys/evaluacion/application/repositorios.dart';
import 'package:lensys/evaluacion/domain/models/shingo_result_data.dart';
import 'package:lensys/evaluacion/domain/shingo_catalogo.dart';

Map<String, ShingoResultData> _tablaInicial() => {
  for (var cat in ShingoCatalogo.categoriasResultados) cat: ShingoResultData(),
};

/// Hojas de resultados Shingo de la evaluación en curso. Las pantallas
/// modifican `tabla` en sitio y luego llaman a [ShingoNotifier.guardar].
class ShingoState {
  const ShingoState(this.tabla, this.version);

  final Map<String, ShingoResultData> tabla;
  final int version;
}

class ShingoNotifier extends Notifier<ShingoState> {
  @override
  ShingoState build() => ShingoState(_tablaInicial(), 0);

  Map<String, ShingoResultData> get tabla => state.tabla;

  void _poner(Map<String, ShingoResultData> tabla) {
    state = ShingoState(tabla, state.version + 1);
  }

  /// Guarda la tabla en la cache local y avisa a quien escucha.
  Future<void> guardar() async {
    final Map<String, String> data = {};
    for (final e in state.tabla.entries) {
      data[e.key] = jsonEncode(e.value.toJson());
    }
    await ref.read(evaluacionCacheProvider).guardarObservaciones(data);
    _poner(state.tabla);
  }

  /// Carga la tabla desde la cache local.
  Future<void> cargar() async {
    final data = await ref.read(evaluacionCacheProvider).cargarObservaciones();
    final Map<String, ShingoResultData> loaded = {};
    for (final e in data.entries) {
      try {
        final decoded = jsonDecode(e.value) as Map<String, dynamic>;
        loaded[e.key] = ShingoResultData.fromJson(decoded);
      } catch (_) {}
    }
    for (var cat in ShingoCatalogo.categoriasResultados) {
      loaded.putIfAbsent(cat, () => ShingoResultData());
    }
    _poner(loaded);
  }

  /// Vuelve a las categorías vacías (sin guardar).
  void reiniciar() => _poner(_tablaInicial());

  /// Reemplaza las hojas en Supabase y sube las imágenes.
  Future<void> sincronizarRemoto({
    required String empresaId,
    required String evaluacionId,
  }) {
    return ref
        .read(shingoRepositoryProvider)
        .reemplazarHojas(
          empresaId: empresaId,
          evaluacionId: evaluacionId,
          tabla: state.tabla,
        );
  }

  /// Carga las hojas desde Supabase y las guarda en la cache local.
  Future<void> cargarRemoto({
    required String empresaId,
    required String evaluacionId,
  }) async {
    try {
      final tabla = await ref
          .read(shingoRepositoryProvider)
          .cargarHojas(empresaId: empresaId, evaluacionId: evaluacionId);
      state = ShingoState(tabla, state.version);
      await guardar();
    } catch (_) {}
  }
}

final shingoProvider = NotifierProvider<ShingoNotifier, ShingoState>(
  ShingoNotifier.new,
);
