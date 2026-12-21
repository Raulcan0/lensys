import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:lensys/evaluacion/domain/nivel.dart';
import 'package:lensys/evaluacion/domain/scoring_service.dart';

/// Tabla con el promedio, los sistemas y las observaciones por nivel de cada
/// comportamiento de una dimensión.
class TablaResultadosDimension extends StatelessWidget {
  const TablaResultadosDimension({
    super.key,
    required this.filas,
    required this.verticalController,
    required this.horizontalController,
  });

  final List<Map<String, dynamic>> filas;
  final ScrollController verticalController;
  final ScrollController horizontalController;

  static const _columnas = [
    'Principio',
    'Comportamiento',
    'Ejecutivo',
    'Gerente',
    'Miembro',
    'Ejecutivo Sistemas',
    'Gerente Sistemas',
    'Miembro Sistemas',
    'Ejecutivo observaciones',
    'Gerente observaciones',
    'Miembro observaciones',
  ];

  @override
  Widget build(BuildContext context) {
    return ScrollConfiguration(
      behavior: const ScrollBehavior().copyWith(
        scrollbars: true,
        dragDevices: {
          PointerDeviceKind.touch,
          PointerDeviceKind.mouse,
          PointerDeviceKind.stylus,
          PointerDeviceKind.unknown,
        },
      ),
      child: Scrollbar(
        thumbVisibility: true,
        controller: verticalController,
        child: SingleChildScrollView(
          controller: verticalController,
          scrollDirection: Axis.vertical,
          child: Scrollbar(
            thumbVisibility: true,
            controller: horizontalController,
            notificationPredicate: (_) => true,
            child: SingleChildScrollView(
              controller: horizontalController,
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.all(8),
              child: DataTable(
                columnSpacing: 36,
                headingRowColor: WidgetStateProperty.resolveWith(
                  (_) => const Color(0xFF003056),
                ),
                dataRowColor: WidgetStateProperty.all(Colors.grey.shade200),
                border: TableBorder.all(color: const Color(0xFF003056)),
                columns: [
                  for (final titulo in _columnas)
                    DataColumn(
                      label: Text(
                        titulo,
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                ],
                rows: _filas(),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<DataRow> _filas() {
    final niveles = [for (final n in Nivel.values) n.etiqueta];
    const estilo = TextStyle(color: Color(0xFF003056));
    return [
      for (final fila in ScoringService.resumenPorComportamiento(filas))
        DataRow(
          cells: [
            DataCell(Text(fila.principio, style: estilo)),
            DataCell(Text(fila.comportamiento, style: estilo)),
            ...niveles.map(
              (n) => DataCell(Text(fila.textoPromedio(n), style: estilo)),
            ),
            ...niveles.map(
              (n) => DataCell(Text(fila.textoSistemas(n), style: estilo)),
            ),
            ...niveles.map(
              (n) => DataCell(Text(fila.textoObservaciones(n), style: estilo)),
            ),
          ],
        ),
    ];
  }
}
