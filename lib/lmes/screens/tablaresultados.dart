import 'package:flutter/material.dart';
import 'package:lensys/lmes/models/lmes_row.dart';
import 'package:lensys/lmes/models/preguntas.dart';
import 'package:lensys/lmes/models/rango_calificacion.dart';
import 'package:lensys/lmes/services/lmes_service.dart';
import 'package:lensys/lmes/widgets/radarchart.dart';

class WeightedTableScreen extends StatefulWidget {
  final List<double> respuestasEvaluacion;
  final List<Tema> temas;
  final String titulo;

  const WeightedTableScreen({
    super.key,
    required this.respuestasEvaluacion,
    required this.temas,
    this.titulo = 'Tabla Calculada',
  });

  @override
  State<WeightedTableScreen> createState() => _WeightedTableScreenState();
}

class _WeightedTableScreenState extends State<WeightedTableScreen> {
  final ScrollController _horizontalController = ScrollController();
  final ScrollController _verticalController = ScrollController();

  final LmesService _service = LmesService();

  void _abrirDashboardGrafico(List<LmesWeightedRow> rowsData) {
    final valores = _service.generarRadar(rowsData);

    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => RadarChartExample(totalPct: valores)),
    );
  }

  @override
  void dispose() {
    _horizontalController.dispose();
    _verticalController.dispose();
    super.dispose();
  }

  String _fmt(num value, {int d = 1}) {
    if (value % 1 == 0) return value.toStringAsFixed(0);
    return value.toStringAsFixed(d);
  }

  DataCell _num(String t, {bool b = false}) => DataCell(
    Align(
      alignment: Alignment.centerRight,
      child: Text(
        t,
        style: b ? const TextStyle(fontWeight: FontWeight.w700) : null,
      ),
    ),
  );

  DataCell _txt(String t, {bool b = false}) => DataCell(
    Text(t, style: b ? const TextStyle(fontWeight: FontWeight.w700) : null),
  );

  List<DataRow> _buildRows(List<LmesWeightedRow> data) {
    final temasPorSeccion = <String, List<int>>{
      for (final s in LmesService.ordenSecciones) s: [],
    };

    for (int i = 0; i < widget.temas.length; i++) {
      final s = _service.normalizarSeccion(widget.temas[i].seccion);
      temasPorSeccion.putIfAbsent(s, () => []).add(i);
    }

    final rows = <DataRow>[];

    int totalRawPosibles = 0;
    int totalRawReales = 0;

    final mapa = {
      for (var r in data.where((e) => e.seccion != 'Total')) r.seccion: r,
    };

    for (final seccion in LmesService.ordenSecciones) {
      final indices = temasPorSeccion[seccion] ?? [];

      final rawPosibles = indices.length * 5;
      final rawReales = indices.fold<int>(
        0,
        (sum, i) => sum + widget.respuestasEvaluacion[i].round(),
      );

      final rawPorcentaje =
          rawPosibles == 0 ? 0.0 : (rawReales / rawPosibles) * 100;

      final grado =
          RangoCalificacion.desdePorcentaje(rawPorcentaje.round()).etiqueta;

      totalRawPosibles += rawPosibles;
      totalRawReales += rawReales;

      final resumen = mapa[seccion];

      rows.add(
        DataRow(
          color: MaterialStateProperty.all(Colors.blue.shade50),
          cells: [
            _txt(seccion, b: true),
            _num(rawPosibles.toString(), b: true),
            _num(rawReales.toString(), b: true),
            _num('${_fmt(rawPorcentaje)}%', b: true),
            _txt(grado, b: true),
            _num(
              rawPosibles == 0 || resumen == null
                  ? '0'
                  : _fmt(resumen.puntosPosibles / rawPosibles),
              b: true,
            ),
            _num(resumen?.puntosPosibles.toString() ?? '0', b: true),
            _num(resumen?.puntosPonderados.toString() ?? '0', b: true),
          ],
        ),
      );

      for (final i in indices) {
        final tema = widget.temas[i];
        final nombre = tema.nombre;
        final real = widget.respuestasEvaluacion[i].round();
        final pct = (real / 5) * 100;

        final gradoItem =
            RangoCalificacion.desdePorcentaje(pct.round()).etiqueta;

        rows.add(
          DataRow(
            cells: [
              _txt('${tema.id}. $nombre'),
              _num('5'),
              _num(real.toString()),
              _num('${pct.toStringAsFixed(0)}%'),
              _txt(gradoItem),
              _txt(''),
              _txt(''),
              _txt(''),
            ],
          ),
        );
      }
    }

    final total = data.last;

    final totalPct =
        totalRawPosibles == 0 ? 0.0 : (totalRawReales / totalRawPosibles) * 100;

    final totalGrado =
        RangoCalificacion.desdePorcentaje(totalPct.round()).etiqueta;

    rows.add(
      DataRow(
        color: MaterialStateProperty.all(Colors.blueGrey.shade100),
        cells: [
          _txt('Total', b: true),
          _num(totalRawPosibles.toString(), b: true),
          _num(totalRawReales.toString(), b: true),
          _num('${_fmt(totalPct)}%', b: true),
          _txt(totalGrado, b: true),
          _txt('Total', b: true),
          _num(total.puntosPosibles.toString(), b: true),
          _num(total.puntosPonderados.toString(), b: true),
        ],
      ),
    );

    return rows;
  }

  @override
  Widget build(BuildContext context) {
    final data = _service.calcularTabla(
      widget.respuestasEvaluacion,
      temas: widget.temas,
    );

    final total = data.last;

    final gradoGlobal = RangoCalificacion.desdePorcentaje(
      total.cumplimientoPorcentaje.round(),
    );

    final rows = _buildRows(data);

    return Scaffold(
      appBar: AppBar(title: Text(widget.titulo)),
      body: Column(
        children: [
          Card(
            margin: const EdgeInsets.all(16),
            child: ListTile(
              title: const Text('Resultado global LMES'),
              subtitle: Text(
                '${total.puntosPonderados}/${total.puntosPosibles} '
                '(${total.cumplimientoPorcentaje.toStringAsFixed(1)}%)',
              ),
              trailing: Chip(label: Text(gradoGlobal.etiqueta)),
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: IconButton(
              icon: const Icon(Icons.radar),
              onPressed: () => _abrirDashboardGrafico(data),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              controller: _verticalController,
              child: SingleChildScrollView(
                controller: _horizontalController,
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  columns: const [
                    DataColumn(label: Text('Sección')),
                    DataColumn(label: Text('Posibles')),
                    DataColumn(label: Text('Reales')),
                    DataColumn(label: Text('%')),
                    DataColumn(label: Text('Grado')),
                    DataColumn(label: Text('Factor')),
                    DataColumn(label: Text('Pts posibles')),
                    DataColumn(label: Text('Pts obtenidos')),
                  ],
                  rows: rows,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
