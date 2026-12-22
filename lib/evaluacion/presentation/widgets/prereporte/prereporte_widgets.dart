import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

/// Piezas visuales del dashboard del prereporte (mismo estilo del Power BI
/// de Lensys: azul marino, dorado y fondo gris claro).
const azulPre = Color(0xFF003056);
const doradoPre = Color(0xFFC9A227);
const grisPre = Color(0xFFD9E1E8);
const fondoPre = Color(0xFFF3F6F9);

const rolesPre = ['ejecutivos', 'gerentes', 'miembros'];
const rolTextoPre = {
  'ejecutivos': 'Ejecutivos',
  'gerentes': 'Gerentes',
  'miembros': 'Miembros',
};
const dimsPre = ['D1', 'D2', 'D3', 'D4'];
const dimTextoPre = {
  'D1': 'Habilitadores culturales',
  'D2': 'Mejora continua',
  'D3': 'Alineación empresarial',
  'D4': 'Resultados',
};
const dimMaxPre = {'D1': 250.0, 'D2': 350.0, 'D3': 200.0, 'D4': 200.0};

String pctPre(num? x) => x == null ? '-' : '${(x * 100).round()}%';

List<Map<String, dynamic>> listaPre(Object? x) => [
  for (final e in (x as List? ?? const []))
    if (e is Map) e.cast<String, dynamic>(),
];

int nivelPre(double p) =>
    p <= 0.2
        ? 1
        : p <= 0.4
        ? 2
        : p <= 0.6
        ? 3
        : p <= 0.8
        ? 4
        : 5;

/// Color de un porcentaje de madurez (rojo → amarillo → verde).
Color colorPct(double? p) {
  if (p == null) return const Color(0xFFF2F2F2);
  final t = ((p - 0.15) / 0.6).clamp(0.0, 1.0);
  return t < 0.5
      ? Color.lerp(const Color(0xFFE57373), const Color(0xFFFFE082), t * 2)!
      : Color.lerp(
        const Color(0xFFFFE082),
        const Color(0xFF81C784),
        (t - 0.5) * 2,
      )!;
}

/// Tarjeta blanca con título, como los visuales del Power BI.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.titulo, required this.child, this.sub});

  final String titulo;
  final String? sub;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: const BorderSide(color: grisPre),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                titulo,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: azulPre,
                  fontSize: 14,
                ),
              ),
              if (sub != null)
                Text(
                  sub!,
                  style: const TextStyle(fontSize: 11, color: Colors.black54),
                ),
              const SizedBox(height: 8),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

/// Indicador grande (card del Power BI).
class Kpi extends StatelessWidget {
  const Kpi({
    super.key,
    required this.titulo,
    required this.valor,
    this.sub = '',
    this.color = azulPre,
  });

  final String titulo;
  final String valor;
  final String sub;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 170,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: grisPre),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            titulo,
            style: const TextStyle(fontSize: 11, color: Colors.black54),
          ),
          const SizedBox(height: 2),
          Text(
            valor,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: color,
            ),
            maxLines: 2,
          ),
          if (sub.isNotEmpty)
            Text(
              sub,
              style: const TextStyle(fontSize: 10, color: Colors.black54),
            ),
        ],
      ),
    );
  }
}

Widget filaKpis(List<Widget> kpis) =>
    Wrap(spacing: 10, runSpacing: 10, children: kpis);

/// Selector tipo "slicer": chips con la opción "Todos".
class Slicer extends StatelessWidget {
  const Slicer({
    super.key,
    required this.titulo,
    required this.opciones,
    required this.valor,
    required this.onCambio,
    this.etiqueta,
  });

  final String titulo;
  final List<String> opciones;
  final String? valor;
  final ValueChanged<String?> onCambio;
  final String Function(String)? etiqueta;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Wrap(
        spacing: 6,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            '$titulo:',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
          ),
          ChoiceChip(
            label: const Text('Todos', style: TextStyle(fontSize: 11)),
            selected: valor == null,
            onSelected: (_) => onCambio(null),
            visualDensity: VisualDensity.compact,
          ),
          for (final o in opciones)
            ChoiceChip(
              label: Text(
                etiqueta?.call(o) ?? o,
                style: const TextStyle(fontSize: 11),
              ),
              selected: valor == o,
              onSelected: (s) => onCambio(s ? o : null),
              visualDensity: VisualDensity.compact,
            ),
        ],
      ),
    );
  }
}

/// Barras verticales agrupadas (0-100%). [onToque] recibe el índice de la
/// barra tocada (para filtrar como en Power BI).
Widget barrasPre({
  required List<String> etiquetas,
  required List<List<double?>> series,
  required List<Color> colores,
  double alto = 230,
  double maxY = 100,
  bool porcentaje = true,
  ValueChanged<int>? onToque,
  int? seleccionado,
}) {
  final ancho = series.length == 1 ? 18.0 : 9.0;
  return SizedBox(
    height: alto,
    child: BarChart(
      BarChartData(
        maxY: maxY,
        gridData: const FlGridData(drawVerticalLine: false),
        borderData: FlBorderData(show: false),
        barTouchData: BarTouchData(
          enabled: true,
          touchCallback: (evento, resp) {
            if (onToque != null &&
                evento is FlTapUpEvent &&
                resp?.spot != null) {
              onToque(resp!.spot!.touchedBarGroupIndex);
            }
          },
          touchTooltipData: BarTouchTooltipData(
            getTooltipItem:
                (g, gi, rod, ri) => BarTooltipItem(
                  '${etiquetas[g.x]}\n${rod.toY.toStringAsFixed(porcentaje ? 0 : 1)}${porcentaje ? '%' : ''}',
                  const TextStyle(color: Colors.white, fontSize: 11),
                ),
          ),
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 34,
              interval: maxY / 5,
              getTitlesWidget:
                  (v, _) => Text(
                    porcentaje ? '${v.toInt()}%' : v.toStringAsFixed(0),
                    style: const TextStyle(fontSize: 9),
                  ),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 42,
              getTitlesWidget:
                  (v, _) => Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      etiquetas[v.toInt()],
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight:
                            seleccionado == v.toInt()
                                ? FontWeight.bold
                                : FontWeight.normal,
                      ),
                    ),
                  ),
            ),
          ),
        ),
        barGroups: [
          for (var i = 0; i < etiquetas.length; i++)
            BarChartGroupData(
              x: i,
              barRods: [
                for (var s = 0; s < series.length; s++)
                  BarChartRodData(
                    toY: (series[s][i] ?? 0) * (porcentaje ? 100 : 1),
                    color:
                        seleccionado == null || seleccionado == i
                            ? colores[s]
                            : colores[s].withAlpha(90),
                    width: ancho,
                  ),
              ],
            ),
        ],
      ),
    ),
  );
}

/// Barras horizontales (ranking), con valor al final y toque opcional.
class Ranking extends StatelessWidget {
  const Ranking({
    super.key,
    required this.etiquetas,
    required this.valores,
    this.colores,
    this.onToque,
    this.seleccionado,
  });

  final List<String> etiquetas;
  final List<double> valores;
  final List<Color>? colores;
  final ValueChanged<int>? onToque;
  final int? seleccionado;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < etiquetas.length; i++)
          InkWell(
            onTap: onToque == null ? null : () => onToque!(i),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  SizedBox(
                    width: 150,
                    child: Text(
                      etiquetas[i],
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight:
                            seleccionado == i
                                ? FontWeight.bold
                                : FontWeight.normal,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Expanded(
                    child: LayoutBuilder(
                      builder:
                          (_, c) => Stack(
                            children: [
                              Container(
                                height: 16,
                                color: const Color(0xFFEEF3F7),
                              ),
                              Container(
                                height: 16,
                                width: c.maxWidth * valores[i].clamp(0.0, 1.0),
                                color:
                                    colores?[i] ??
                                    (seleccionado == null || seleccionado == i
                                        ? azulPre
                                        : azulPre.withAlpha(90)),
                              ),
                            ],
                          ),
                    ),
                  ),
                  SizedBox(
                    width: 42,
                    child: Text(
                      pctPre(valores[i]),
                      textAlign: TextAlign.right,
                      style: const TextStyle(fontSize: 11),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Gráfica de línea con una o varias series (valores absolutos).
Widget lineasPre({
  required List<String> etiquetas,
  required List<List<double?>> series,
  required List<Color> colores,
  List<String>? nombres,
  double alto = 220,
  bool barrasPrimera = false,
}) {
  double minY = double.infinity, maxY = -double.infinity;
  for (final s in series) {
    for (final v in s) {
      if (v == null) continue;
      minY = v < minY ? v : minY;
      maxY = v > maxY ? v : maxY;
    }
  }
  if (minY == double.infinity) {
    minY = 0;
    maxY = 1;
  }
  final margen =
      (maxY - minY).abs() * 0.15 + (maxY == 0 ? 1 : maxY.abs() * 0.02);
  final paso = etiquetas.length > 12 ? (etiquetas.length / 8).ceil() : 1;
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SizedBox(
        height: alto,
        child: LineChart(
          LineChartData(
            minY: minY - margen,
            maxY: maxY + margen,
            gridData: const FlGridData(drawVerticalLine: false),
            borderData: FlBorderData(show: false),
            titlesData: FlTitlesData(
              topTitles: const AxisTitles(
                sideTitles: SideTitles(showTitles: false),
              ),
              rightTitles: const AxisTitles(
                sideTitles: SideTitles(showTitles: false),
              ),
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 44,
                  getTitlesWidget:
                      (v, _) => Text(
                        v.abs() >= 100
                            ? v.toStringAsFixed(0)
                            : v.toStringAsFixed(2),
                        style: const TextStyle(fontSize: 9),
                      ),
                ),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 30,
                  interval: 1,
                  getTitlesWidget: (v, _) {
                    final i = v.toInt();
                    if (i < 0 || i >= etiquetas.length || i % paso != 0) {
                      return const SizedBox.shrink();
                    }
                    return Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        etiquetas[i],
                        style: const TextStyle(fontSize: 9),
                      ),
                    );
                  },
                ),
              ),
            ),
            lineBarsData: [
              for (var s = 0; s < series.length; s++)
                LineChartBarData(
                  spots: [
                    for (var i = 0; i < etiquetas.length; i++)
                      if (series[s][i] != null)
                        FlSpot(i.toDouble(), series[s][i]!),
                  ],
                  color: colores[s],
                  barWidth: s == 0 ? 2.5 : 1.8,
                  dashArray: s == 0 ? null : [5, 4],
                  isCurved: false,
                  dotData: FlDotData(show: etiquetas.length <= 24),
                ),
            ],
          ),
        ),
      ),
      if (nombres != null)
        Wrap(
          spacing: 12,
          children: [
            for (var s = 0; s < nombres.length; s++)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.square, size: 12, color: colores[s]),
                  Text(' ${nombres[s]}', style: const TextStyle(fontSize: 11)),
                ],
              ),
          ],
        ),
    ],
  );
}

/// Dona con su leyenda (por ejemplo, cobertura de categorías o checklist).
Widget donaPre({
  required Map<String, int> datos,
  required Map<String, Color> colores,
  double alto = 160,
}) {
  final total = datos.values.fold(0, (a, b) => a + b);
  return Row(
    children: [
      SizedBox(
        width: alto,
        height: alto,
        child: PieChart(
          PieChartData(
            centerSpaceRadius: alto / 4,
            sectionsSpace: 2,
            sections: [
              for (final e in datos.entries)
                if (e.value > 0)
                  PieChartSectionData(
                    value: e.value.toDouble(),
                    color: colores[e.key] ?? azulPre,
                    title: '${e.value}',
                    radius: alto / 5,
                    titleStyle: const TextStyle(
                      fontSize: 11,
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
            ],
          ),
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final e in datos.entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  children: [
                    Icon(Icons.circle, size: 10, color: colores[e.key]),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${e.key}: ${e.value}'
                        '${total == 0 ? '' : ' (${(100 * e.value / total).round()}%)'}',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ],
  );
}

/// Tabla con encabezado azul claro, celdas con color opcional y scroll
/// horizontal si no cabe.
class TablaPre extends StatelessWidget {
  const TablaPre({
    super.key,
    required this.encabezados,
    required this.filas,
    this.anchos,
    this.colores,
    this.onToqueFila,
  });

  final List<String> encabezados;
  final List<List<String>> filas;
  final List<double>? anchos;

  /// Color de fondo por [fila][columna] (null = sin color).
  final List<List<Color?>>? colores;
  final ValueChanged<int>? onToqueFila;

  @override
  Widget build(BuildContext context) {
    final w = anchos ?? List.filled(encabezados.length, 120.0);
    Widget celda(
      String t,
      double ancho, {
      Color? fondo,
      bool negrita = false,
    }) => Container(
      width: ancho,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      decoration: BoxDecoration(
        color: fondo,
        border: const Border(
          right: BorderSide(color: grisPre),
          bottom: BorderSide(color: grisPre),
        ),
      ),
      child: Text(
        t,
        style: TextStyle(
          fontSize: 11,
          fontWeight: negrita ? FontWeight.bold : FontWeight.normal,
        ),
      ),
    );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              for (var c = 0; c < encabezados.length; c++)
                celda(
                  encabezados[c],
                  w[c],
                  fondo: const Color(0xFFEEF3F7),
                  negrita: true,
                ),
            ],
          ),
          for (var f = 0; f < filas.length; f++)
            InkWell(
              onTap: onToqueFila == null ? null : () => onToqueFila!(f),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var c = 0; c < encabezados.length; c++)
                      celda(
                        c < filas[f].length ? filas[f][c] : '',
                        w[c],
                        fondo: colores?[f][c],
                      ),
                  ],
                ),
              ),
            ),
          if (filas.isEmpty)
            const Padding(
              padding: EdgeInsets.all(8),
              child: Text('Sin datos', style: TextStyle(fontSize: 12)),
            ),
        ],
      ),
    );
  }
}

/// Recuadro de síntesis de la página (dorado, como en el Power BI).
class SintesisPre extends StatelessWidget {
  const SintesisPre({super.key, required this.datos});

  final Map<String, dynamic>? datos;

  @override
  Widget build(BuildContext context) {
    final d = datos;
    if (d == null) return const SizedBox.shrink();
    const partes = [
      ('hallazgos', 'Hallazgos', azulPre),
      ('resumen', 'Resumen', azulPre),
      ('fortalezas', 'Fortalezas', Color(0xFF2E7D32)),
      ('oportunidades', 'Oportunidades', Color(0xFFC0392B)),
      ('acciones', 'Acciones sistémicas', Color(0xFFB8860B)),
    ];
    final hay = partes.any((p) => '${d[p.$1] ?? ''}'.trim().isNotEmpty);
    if (!hay) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: doradoPre, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Síntesis de la página',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: azulPre,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 6),
          for (final (k, t, c) in partes)
            if ('${d[k] ?? ''}'.trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '$t: ',
                        style: TextStyle(fontWeight: FontWeight.bold, color: c),
                      ),
                      TextSpan(text: '${d[k]}'),
                    ],
                  ),
                  style: const TextStyle(fontSize: 12),
                ),
              ),
        ],
      ),
    );
  }
}

Widget leyendaPre(List<(Color, String)> items) => Wrap(
  spacing: 12,
  children: [
    for (final (c, t) in items)
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.square, color: c, size: 12),
          Text(' $t', style: const TextStyle(fontSize: 11)),
        ],
      ),
  ],
);

/// Muestra los detalles de un elemento en una hoja inferior.
void detallePre(
  BuildContext context,
  String titulo,
  List<(String, String)> campos,
) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder:
        (_) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.5,
          builder:
              (_, ctrl) => ListView(
                controller: ctrl,
                padding: const EdgeInsets.all(16),
                children: [
                  Text(
                    titulo,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: azulPre,
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (final (k, v) in campos)
                    if (v.trim().isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: '$k: ',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              TextSpan(text: v),
                            ],
                          ),
                        ),
                      ),
                ],
              ),
        ),
  );
}
