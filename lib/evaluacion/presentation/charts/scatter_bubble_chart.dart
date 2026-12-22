import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:lensys/evaluacion/domain/shingo_catalogo.dart';

class ScatterData {
  final double x;
  final double y;
  final Color color;
  final String cargo;
  final double radius;

  const ScatterData({
    required this.x,
    required this.y,
    required this.color,
    required this.cargo,
    this.radius = 14,
  });
}

class ScatterBubbleChart extends StatelessWidget {
  final List<ScatterData> data;
  final bool isDetail;

  /// Principios del eje Y, en orden (los del modelo de la empresa).
  final List<String> principleNames;

  const ScatterBubbleChart({
    super.key,
    required this.data,
    this.principleNames = ShingoCatalogo.principios,
    this.isDetail = false,
  });

  @override
  Widget build(BuildContext context) {
    const double minX = 0.0;
    const double maxX = 5.0;
    const double minY = 1.0;
    final double maxY = principleNames.length.toDouble();

    final puntos =
        data.map((d) {
          return ScatterSpot(
            d.x.clamp(minX, maxX),
            d.y.clamp(minY, maxY),
            dotPainter: FlDotCirclePainter(color: d.color, radius: d.radius),
          );
        }).toList();

    // Altura fija (igual que tu dashboard), ancho expandido
    return Center(
      child: SizedBox(
        height: 428, // 👈 misma altura
        width: MediaQuery.of(context).size.width * 1.35, // 👈 35% más ancho
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: ScatterChart(
            ScatterChartData(
              minX: minX,
              maxX: maxX,
              minY: minY,
              maxY: maxY,
              gridData: FlGridData(
                show: true,
                drawHorizontalLine: true,
                drawVerticalLine: true,
                horizontalInterval: 1,
                verticalInterval: 0.5,
                getDrawingHorizontalLine:
                    (value) => FlLine(
                      color: Colors.grey.withOpacity(0.3),
                      strokeWidth: 1,
                    ),
                getDrawingVerticalLine:
                    (value) => FlLine(
                      color: Colors.grey.withOpacity(0.3),
                      strokeWidth: 1,
                    ),
              ),
              borderData: FlBorderData(
                show: true,
                border: const Border(
                  bottom: BorderSide(color: Colors.black, width: 2),
                  left: BorderSide(color: Colors.black, width: 2),
                ),
              ),
              titlesData: FlTitlesData(
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    interval: 1,
                    reservedSize: 180,
                    getTitlesWidget: (value, meta) {
                      final idx = value.toInt();
                      if (idx >= 1 && idx <= principleNames.length) {
                        return Padding(
                          padding: const EdgeInsets.only(right: 4.0),
                          child: Text(
                            principleNames[idx - 1],
                            style: const TextStyle(
                              fontSize: 13,
                              color: Colors.black,
                            ),
                            textAlign: TextAlign.right,
                          ),
                        );
                      }
                      return const SizedBox.shrink();
                    },
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    interval: 0.5,
                    getTitlesWidget:
                        (value, meta) => Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            value.toStringAsFixed(1),
                            style: const TextStyle(
                              fontSize: 10,
                              color: Colors.black,
                            ),
                          ),
                        ),
                  ),
                ),
                topTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                rightTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
              ),
              scatterSpots: puntos,
              scatterTouchData: ScatterTouchData(
                enabled: true,
                handleBuiltInTouches: true,
                touchTooltipData: ScatterTouchTooltipData(
                  getTooltipItems:
                      (ScatterSpot spot) => ScatterTooltipItem(
                        'Promedio: ${spot.x.toStringAsFixed(2)}',
                        textStyle: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                        ),
                      ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
