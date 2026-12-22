import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';

class MultiRingChart extends StatelessWidget {
  final Map<String, double> puntosObtenidos;
  final bool isDetail;

  const MultiRingChart({
    super.key,
    required this.puntosObtenidos,
    this.isDetail = false,
  });

  static const Map<String, double> puntosTotales = {
    'IMPULSORES CULTURALES': 250.0,
    'MEJORA CONTINUA': 350.0,
    'ALINEAMIENTO EMPRESARIAL': 200.0,
  };

  static const Map<String, Color> coloresPorDimension = {
    'IMPULSORES CULTURALES': Color.fromARGB(255, 122, 141, 245),
    'MEJORA CONTINUA': Color.fromARGB(255, 67, 78, 141),
    'ALINEAMIENTO EMPRESARIAL': Color.fromARGB(255, 14, 24, 78),
  };

  @override
  Widget build(BuildContext context) {
    final dimensiones = puntosTotales.keys.toList();
    final int n = dimensiones.length;

    return LayoutBuilder(
      builder: (context, constraints) {
        final bool isMobile = constraints.maxWidth < 600;

        final double chartSize =
            (isDetail ? 0.8 : 0.5) *
            (constraints.maxWidth < constraints.maxHeight
                ? constraints.maxWidth
                : constraints.maxHeight);
        final double maxRadius = chartSize / 2;
        final double ringWidth = (maxRadius * 0.6) / n;
        final double centerRadius = maxRadius * 0.3;

        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 60, 16, 16), // 👈 BAJADO 60px
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Resultados por Dimensión',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF003056),
                ),
              ),
              const SizedBox(height: 20),
              isMobile
                  ? Column(
                    children: [
                      _buildChart(
                        dimensiones,
                        maxRadius,
                        ringWidth,
                        centerRadius,
                      ),
                      const SizedBox(height: 20),
                      _buildLegendColumn(),
                    ],
                  )
                  : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 2, child: _buildLegendColumn()),
                      const SizedBox(width: 16),
                      Expanded(
                        flex: 3,
                        child: _buildChart(
                          dimensiones,
                          maxRadius,
                          ringWidth,
                          centerRadius,
                        ),
                      ),
                    ],
                  ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildChart(
    List<String> dimensiones,
    double maxRadius,
    double ringWidth,
    double centerRadius,
  ) {
    return SizedBox(
      width: maxRadius * 2,
      height: maxRadius * 2,
      child: Stack(
        alignment: Alignment.center,
        children: List.generate(dimensiones.length, (index) {
          final nombre = dimensiones[index];
          final double totalPuntos = puntosTotales[nombre]!;
          final double promedioObtenido = puntosObtenidos[nombre] ?? 0;
          final double porcentaje = (promedioObtenido / 5.0).clamp(0.0, 1.0);
          final double outerRadius = maxRadius - index * ringWidth;
          final double innerRadius = outerRadius - ringWidth;
          final double actualCenterRadius =
              index == dimensiones.length - 1 ? centerRadius : innerRadius;

          return PieChart(
            PieChartData(
              startDegreeOffset: -90,
              sectionsSpace: 0,
              centerSpaceRadius: actualCenterRadius,
              sections: [
                PieChartSectionData(
                  value: porcentaje * totalPuntos,
                  color: coloresPorDimension[nombre],
                  radius: outerRadius,
                  showTitle: false,
                ),
                PieChartSectionData(
                  value: (1 - porcentaje) * totalPuntos,
                  color: Colors.white,
                  radius: outerRadius,
                  showTitle: false,
                ),
              ],
            ),
          );
        }),
      ),
    );
  }

  Widget _buildLegendColumn() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children:
          puntosTotales.keys.map((nombre) {
            final promedioObtenido = puntosObtenidos[nombre] ?? 0;
            final totalPuntos = puntosTotales[nombre]!;
            final puntosCalculados = (promedioObtenido / 5.0) * totalPuntos;

            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 16,
                    height: 16,
                    decoration: BoxDecoration(
                      color: coloresPorDimension[nombre],
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        nombre,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF003056),
                        ),
                      ),
                      Text(
                        '${puntosCalculados.round()}/${totalPuntos.round()} pts',
                        style: const TextStyle(fontSize: 13),
                      ),
                    ],
                  ),
                ],
              ),
            );
          }).toList(),
    );
  }
}
