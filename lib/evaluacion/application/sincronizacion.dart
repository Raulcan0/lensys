import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lensys/evaluacion/application/repositorios.dart';

/// Estado de los cambios hechos sin conexión.
class EstadoSincronizacion {
  const EstadoSincronizacion({
    this.pendientes = 0,
    this.sincronizando = false,
    this.ultimoIntento,
  });

  /// Asociados y calificaciones que faltan por subir.
  final int pendientes;
  final bool sincronizando;
  final DateTime? ultimoIntento;
}

/// Sube a Supabase lo que se guardó sin conexión: primero los asociados
/// nuevos (las calificaciones dependen de ellos) y después las
/// calificaciones con sus evidencias. Se ejecuta al abrir la app, cada
/// minuto mientras haya pendientes, al guardar y al pedirlo el usuario.
class SincronizacionNotifier extends Notifier<EstadoSincronizacion> {
  static const _intervalo = Duration(minutes: 1);
  Timer? _timer;

  @override
  EstadoSincronizacion build() {
    ref.onDispose(() => _timer?.cancel());
    return const EstadoSincronizacion();
  }

  /// Arranca la sincronización periódica (llamar una vez al iniciar).
  void iniciar() {
    _timer?.cancel();
    _timer = Timer.periodic(_intervalo, (_) {
      if (state.pendientes > 0) sincronizar();
    });
    sincronizar();
  }

  /// Recalcula cuántos cambios faltan por subir.
  Future<void> actualizarPendientes() async {
    final n = await ref.read(colaSincronizacionProvider).total();
    state = EstadoSincronizacion(
      pendientes: n,
      sincronizando: state.sincronizando,
      ultimoIntento: state.ultimoIntento,
    );
  }

  /// Intenta subir todo lo pendiente. Devuelve cuántos cambios se subieron.
  Future<int> sincronizar() async {
    if (state.sincronizando) return 0;
    state = EstadoSincronizacion(
      pendientes: state.pendientes,
      sincronizando: true,
      ultimoIntento: state.ultimoIntento,
    );
    var subidos = 0;
    try {
      subidos += await ref.read(asociadoRepositoryProvider).subirPendientes();
      subidos +=
          await ref.read(calificacionRepositoryProvider).subirPendientes();
    } catch (e) {
      debugPrint('Error al sincronizar pendientes: $e');
    } finally {
      final n = await ref.read(colaSincronizacionProvider).total();
      state = EstadoSincronizacion(
        pendientes: n,
        sincronizando: false,
        ultimoIntento: DateTime.now(),
      );
    }
    return subidos;
  }
}

final sincronizacionProvider =
    NotifierProvider<SincronizacionNotifier, EstadoSincronizacion>(
      SincronizacionNotifier.new,
    );
