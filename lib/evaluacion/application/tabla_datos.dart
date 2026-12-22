import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lensys/evaluacion/application/repositorios.dart';
import 'package:lensys/evaluacion/domain/shingo_catalogo.dart';
import 'package:lensys/evaluacion/domain/texto.dart';

/// Tabla de resultados en memoria ('Dimensión N' -> id -> filas) y un
/// contador que cambia cada vez que se avisa de datos nuevos.
class TablaDatosState {
  const TablaDatosState(this.tabla, this.version);

  final TablaDatos tabla;
  final int version;
}

class TablaDatosNotifier extends Notifier<TablaDatosState> {
  @override
  TablaDatosState build() => TablaDatosState(ShingoCatalogo.tablaVacia(), 0);

  TablaDatos get tabla => state.tabla;

  /// Cambia la tabla; con [notificar] avisa a quien escucha `version`
  /// (el dashboard recarga desde la cache).
  void reemplazar(TablaDatos tabla, {bool notificar = true}) {
    state = TablaDatosState(
      tabla,
      notificar ? state.version + 1 : state.version,
    );
  }

  void notificarCambio() => reemplazar(state.tabla);

  /// Carga la tabla guardada en cache si tiene datos (sin avisar cambio).
  Future<void> cargarDesdeCache() async {
    final data = await ref.read(evaluacionCacheProvider).cargarTablas();
    if (data.values.any((m) => m.isNotEmpty)) {
      reemplazar(data, notificar: false);
    }
  }

  /// Vacía la tabla, la guarda en cache y avisa.
  Future<void> vaciar() async {
    final vacia = ShingoCatalogo.tablaVacia();
    state = TablaDatosState(vacia, state.version);
    await ref.read(evaluacionCacheProvider).guardarTablas(vacia);
    notificarCambio();
  }

  /// Descarga las calificaciones de la empresa, guarda la cache y avisa.
  Future<void> sincronizarEmpresa(String empresaId) async {
    final tabla = await ref
        .read(evaluacionCacheProvider)
        .syncEvaluacionPorEmpresa(empresaId);
    reemplazar(tabla);
  }

  /// Inserta o actualiza la fila de un comportamiento calificado, guarda la
  /// cache y avisa.
  Future<void> actualizarDato(
    String evaluacionId, {
    required String dimension,
    required String principio,
    required String comportamiento,
    required String cargo,
    required int valor,
    required List<String> sistemas,
    required String dimensionId,
    required String asociadoId,
    required String observaciones,
  }) async {
    final tablaDatos = state.tabla;
    final tablaDim = tablaDatos.putIfAbsent(dimension, () => {});
    final lista = tablaDim.putIfAbsent(evaluacionId, () => []);

    final nPrincipio = normalizarClaveTabla(principio);
    final nComportamiento = normalizarClaveTabla(comportamiento);
    final nCargo = normalizarClaveTabla(cargo);
    final nDimensionId = numeroDeDimension(dimensionId);

    // Búsqueda tolerante (evita duplicados por mayúsculas/variantes).
    final idx = lista.indexWhere((item) {
      try {
        final itemPrincipio = normalizarClaveTabla(
          item['principio']?.toString() ?? '',
        );
        final itemComp = normalizarClaveTabla(
          item['comportamiento']?.toString() ?? '',
        );
        final itemCargoRaw = normalizarClaveTabla(
          item['cargo_raw']?.toString() ?? '',
        );
        final itemDim = numeroDeDimension(
          item['dimension_id']?.toString() ?? '',
        );
        final itemAsociado = item['asociado_id']?.toString() ?? '';

        if (itemAsociado != asociadoId) return false;

        if (nDimensionId.isNotEmpty && itemDim.isNotEmpty) {
          if (nDimensionId != itemDim) return false;
        }

        if (itemPrincipio != nPrincipio) return false;
        if (itemComp != nComportamiento) return false;

        // El cargo coincide por palabra clave o por normalización completa.
        bool cargoMatch = false;
        if (itemCargoRaw.contains('miembro') && nCargo.contains('miembro')) {
          cargoMatch = true;
        }
        if (itemCargoRaw.contains('gerente') && nCargo.contains('gerente')) {
          cargoMatch = true;
        }
        if (itemCargoRaw.contains('ejecutivo') &&
            nCargo.contains('ejecutivo')) {
          cargoMatch = true;
        }
        if (itemCargoRaw == nCargo) cargoMatch = true;

        return cargoMatch;
      } catch (_) {
        return false;
      }
    });

    final row = {
      'principio': principio,
      'comportamiento': comportamiento,
      // 'cargo' es la versión legible, 'cargo_raw' preserva el original
      'cargo': cargo,
      'cargo_raw': cargo,
      'valor': valor,
      'sistemas': sistemas,
      'dimension_id': dimensionId,
      'asociado_id': asociadoId,
      'observaciones': observaciones,
      'updatedAt': DateTime.now().toIso8601String(),
    };

    if (idx >= 0) {
      final existing = Map<String, dynamic>.from(lista[idx]);
      // Sin sistemas nuevos se conservan los previos.
      if ((sistemas.isEmpty) && existing['sistemas'] != null) {
        row['sistemas'] = parseSistemas(existing['sistemas']);
      }
      // Sin observaciones nuevas se conservan las previas.
      if ((observaciones.toString().trim().isEmpty) &&
          existing['observaciones'] is String) {
        row['observaciones'] = existing['observaciones'];
      }
      existing.addAll(row);
      lista[idx] = existing;
    } else {
      lista.add(row);
    }

    await ref.read(evaluacionCacheProvider).guardarTablas(tablaDatos);
    notificarCambio();
  }
}

final tablaDatosProvider =
    NotifierProvider<TablaDatosNotifier, TablaDatosState>(
      TablaDatosNotifier.new,
    );

/// Escucha en tiempo real las calificaciones de una empresa y, ante cada
/// cambio, vuelve a sincronizar la tabla de resultados.
class EvaluacionAutoSync {
  EvaluacionAutoSync(this._ref);

  final Ref _ref;
  StreamSubscription<dynamic>? _suscripcion;
  String? _empresaId;

  Future<void> iniciarEscucha(String empresaId) async {
    if (_empresaId == empresaId && _suscripcion != null) return;
    _empresaId = empresaId;
    _suscripcion?.cancel();

    final tabla = _ref.read(tablaDatosProvider.notifier);
    try {
      _suscripcion = _ref
          .read(calificacionRepositoryProvider)
          .streamPorEmpresa(empresaId)
          .listen(
            (eventos) async {
              debugPrint(
                '🔄 Cambios detectados en calificaciones (${eventos.length})',
              );
              await tabla.sincronizarEmpresa(empresaId);
            },
            // Sin conexión el canal realtime falla; se usa la copia local.
            onError: (Object e) => debugPrint('Realtime sin conexión: $e'),
          );
    } catch (e, st) {
      debugPrint('⚠️ Error iniciando la suscripción realtime: $e');
      debugPrint(st.toString());
      // Fallback: sincronizar una vez (sin esperar).
      tabla.sincronizarEmpresa(empresaId).catchError((err) {
        debugPrint('Error en syncEvaluacionPorEmpresa fallback: $err');
      });
    }
  }

  void detenerEscucha() {
    _suscripcion?.cancel();
    _suscripcion = null;
  }

  bool get estaEscuchando => _suscripcion != null;
}

final evaluacionAutoSyncProvider = Provider<EvaluacionAutoSync>((ref) {
  final sync = EvaluacionAutoSync(ref);
  ref.onDispose(sync.detenerEscucha);
  return sync;
});
