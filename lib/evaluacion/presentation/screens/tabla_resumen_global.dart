import 'package:lensys/evaluacion/application/shingo_resultados.dart';
import 'package:lensys/evaluacion/application/tabla_datos.dart';
import 'package:lensys/evaluacion/presentation/widgets/tabla_puntuacion_global.dart';
import 'package:flutter/material.dart';
import 'package:lensys/evaluacion/domain/scoring_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lensys/evaluacion/presentation/widgets/shingo/tabla_resultados_shingo.dart';
import 'package:lensys/evaluacion/presentation/widgets/termometro.dart';

class TablaResumenGlobal extends ConsumerWidget {
  final Map<String, Map<String, double>> promediosPorDimension;

  const TablaResumenGlobal({
    super.key,
    required this.promediosPorDimension,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Valores al abrir la pantalla (como antes, no se recalculan en vivo).
    final tablaShingo = ref.read(shingoProvider).tabla;

    // Calcular puntos globales (máx 800)
    final puntosGlobales = ScoringService.totalPuntosGlobal(
      ref.read(tablaDatosProvider).tabla,
    );

    // Obtener resumen Shingo actual
    final resumenShingo = ShingoResumenService.generarResumen(tablaShingo);
    final puntosShingo =
        resumenShingo.isNotEmpty ? resumenShingo.last.puntos : 0.0;

    // Suma total global (máx 1000)
    final puntosTotales = puntosGlobales + puntosShingo;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Score Global',
          style: TextStyle(color: Colors.white),
          textAlign: TextAlign.center,
        ),
        centerTitle: true,
        backgroundColor: Theme.of(context).primaryColor,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // ======================================================
              // TABLA DE PUNTUACIÓN GLOBAL POR DIMENSIONES
              // ======================================================
              TablaPuntuacionGlobal(
                promediosPorDimension: promediosPorDimension,
              ),
              const SizedBox(height: 32),

      

              // ======================================================
              // TABLA DE RESULTADOS SHINGO (NORMAL)
              // ======================================================
              TablaResultadosShingo(
                resultados: tablaShingo,
              ),
                      const SizedBox(height: 40),

              // ======================================================
              // TERMÓMETRO GLOBAL CENTRADO Y PROPORCIONAL
              // ======================================================
                      Center(
                        child: TermometroGlobal(
                          valorObtenido: puntosTotales,
                        ),
                      ),
              

              const SizedBox(height: 40),
            ],
          ),
        ),
      ),
    );
  }
}
