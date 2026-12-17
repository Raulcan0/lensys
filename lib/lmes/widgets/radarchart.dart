import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:lensys/lmes/services/lmes_service.dart';

class RadarChartExample extends StatelessWidget {
  final List<double> totalPct; // 0–100 reales

  const RadarChartExample({super.key, required this.totalPct});

  @override
  Widget build(BuildContext context) {
    final titles = LmesService.ordenSecciones;

    // 🔒 Clamp
    final datos = totalPct.map((v) => v.clamp(0, 100).toDouble()).toList();

    // Escala fija 0–100 para representar porcentaje real.
    final referenciaCero = List<RadarEntry>.generate(
      titles.length,
      (_) => const RadarEntry(value: 0),
      growable: false,
    );
    final referenciaCien = List<RadarEntry>.generate(
      titles.length,
      (_) => const RadarEntry(value: 100),
      growable: false,
    );

    return Scaffold(
      appBar: AppBar(title: const Text("Radar LMES")),
      body: Center(
        child: SizedBox(
          width: 550,
          height: 550,
          child: RadarChart(
            RadarChartData(
              dataSets: [
                RadarDataSet(
                  dataEntries: datos.map((v) => RadarEntry(value: v)).toList(),
                  borderColor: Colors.blue,
                  fillColor: Colors.blue.withOpacity(0.3),
                  entryRadius: 2,
                ),
                RadarDataSet(
                  dataEntries: referenciaCero,
                  borderColor: Colors.transparent,
                  fillColor: Colors.transparent,
                  borderWidth: 0,
                  entryRadius: 0,
                ),
                RadarDataSet(
                  dataEntries: referenciaCien,
                  borderColor: Colors.transparent,
                  fillColor: Colors.transparent,
                  borderWidth: 0,
                  entryRadius: 0,
                ),
              ],

              // Escala visual: 0–100 en pasos de 10.
              tickCount: 10,
              isMinValueAtCenter: true,
              ticksTextStyle: const TextStyle(fontSize: 10),
              tickBorderData: const BorderSide(color: Colors.grey),
              gridBorderData: BorderSide(color: Colors.grey.withOpacity(0.5)),
              radarBorderData: const BorderSide(color: Colors.grey),

              getTitle: (index, angle) {
                if (index >= titles.length) {
                  return const RadarChartTitle(text: '');
                }
                return RadarChartTitle(text: titles[index]);
              },
            ),
          ),
        ),
      ),
    );
  }
}
