import 'package:lensys/evaluacion/screens/shingo_result.dart';
import 'package:lensys/evaluacion/widgets/tabla_puntuacion_global.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../widgets/tabla_shingo.dart';
import '../widgets/termometro.dart';
import 'package:lensys/evaluacion/screens/tablas_screen.dart';

class TablaResumenGlobal extends ConsumerWidget {
  final Map<String, Map<String, double>> promediosPorDimension;

  const TablaResumenGlobal({
    super.key,
    required this.promediosPorDimension,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Calcular puntos globales (máx 800)
    final puntosGlobales = AuxTablaService.obtenerTotalPuntosGlobal();

    // Obtener resumen Shingo actual
    final resumenShingo =
        ShingoResumenService.generarResumen(ShingoCategorias.tablaShingo);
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
                puntuacionGlobal: const {
                  'Dimensión 1': 250.0,
                  'Dimensión 2': 350.0,
                  'Dimensión 3': 200.0,
                },
              ),
              const SizedBox(height: 32),

      

              // ======================================================
              // TABLA DE RESULTADOS SHINGO (NORMAL)
              // ======================================================
              TablaResultadosShingo(
                resultados: ShingoCategorias.tablaShingo,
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
