import 'dart:developer' as dev;

import 'package:lensys/evaluacion/domain/models/dimension.dart';
import 'package:lensys/evaluacion/domain/models/reporte_comportamiento.dart';
import 'package:lensys/evaluacion/domain/nivel.dart';
import 'package:lensys/evaluacion/domain/scoring_service.dart';
import 'package:lensys/evaluacion/domain/shingo_catalogo.dart';
import 'package:lensys/evaluacion/domain/texto.dart';

/// Arma los datos de los reportes (PDF, Word y Excel) a partir de las
/// calificaciones y de los JSON de benchmark. Lógica pura.
class ReporteBuilder {
  ReporteBuilder._();

  /// Calificación C1..C5 que corresponde a un promedio 0..5.
  static String calificacionDesdePromedio(double promedio) {
    if (promedio <= 1.0) return 'C1';
    if (promedio <= 2.0) return 'C2';
    if (promedio <= 3.0) return 'C3';
    if (promedio <= 4.0) return 'C4';
    return 'C5';
  }

  /// Nombre del comportamiento tal como aparece en los JSON de benchmark.
  static String comportamientoEnJson(String comportamiento) {
    if (!ShingoCatalogo.comportamientos.contains(comportamiento)) {
      dev.log(
        '⚠️ Comportamiento no reconocido: "$comportamiento"',
        name: 'ReporteBuilder',
      );
    }
    return comportamiento;
  }

  static String _nivelJson(String clave) =>
      (Nivel.desdeClave(clave) ?? Nivel.ejecutivo).nivelJson;

  static Map<String, dynamic>? _buscar(
    List<Map<String, dynamic>> benchmarkData,
    String comportamiento,
    String nivel,
  ) {
    final normComp = normalizarBenchmark(comportamientoEnJson(comportamiento));
    final nivelJson = _nivelJson(nivel);
    for (final item in benchmarkData) {
      final raw = item['BENCHMARK DE COMPORTAMIENTOS']?.toString() ?? '';
      final baseName = normalizarBenchmark(raw).split(':').first.trim();
      if ((baseName.contains(normComp) || normComp.contains(baseName)) &&
          item['NIVEL'] == nivelJson) {
        return item;
      }
    }
    return null;
  }

  /// Interpretación (texto C1..C5) del JSON para comportamiento, nivel
  /// ('E'|'G'|'M') y promedio.
  static String interpretacion(
    List<Map<String, dynamic>> benchmarkData,
    String comportamiento,
    String nivel,
    double promedio,
  ) {
    final calificacion = calificacionDesdePromedio(promedio);
    final item = _buscar(benchmarkData, comportamiento, nivel);
    if (item != null) {
      return item[calificacion]?.toString() ?? 'Sin interpretación disponible';
    }
    return 'Interpretación no encontrada para $comportamiento - $nivel - $calificacion';
  }

  /// Benchmark por cargo del JSON.
  static String benchmarkPorCargo(
    List<Map<String, dynamic>> benchmarkData,
    String comportamiento,
    String nivel,
  ) {
    final item = _buscar(benchmarkData, comportamiento, nivel);
    if (item != null) {
      return item['BENCHMARK POR NIVEL']?.toString() ??
          'Benchmark no disponible';
    }
    return 'Benchmark no encontrado para $comportamiento - $nivel';
  }

  /// Un [ReporteComportamiento] por cada comportamiento de [dimensiones],
  /// con promedio, interpretación, benchmark, hallazgos y sistemas por nivel.
  static List<ReporteComportamiento> construir({
    required List<Map<String, dynamic>> raw,
    required List<Dimension> dimensiones,
    required List<Map<String, dynamic>> benchmarkData,
  }) {
    final List<ReporteComportamiento> reporteData = [];
    final Map<String, Map<String, List<Map<String, dynamic>>>> datosAgrupados =
        {};

    for (final row in raw) {
      final compNombre = row['comportamiento'] as String?;
      if (compNombre == null) continue;
      final nivelKey =
          Nivel.desdeCargo((row['cargo_raw'] as String?) ?? '')?.clave;
      if (nivelKey == null) continue;
      datosAgrupados
          .putIfAbsent(compNombre, () => {})
          .putIfAbsent(nivelKey, () => [])
          .add(row);
    }

    for (final comp in ScoringService.comportamientosDe(dimensiones)) {
      final Map<String, NivelEvaluacion> nivelesData = {};

      for (final nivel in ['E', 'G', 'M']) {
        final filasNivel = datosAgrupados[comp.nombre]?[nivel] ?? [];
        double suma = 0;
        int conteo = 0;
        final Set<String> sistemas = {};
        final List<String> observaciones = [];

        for (final fila in filasNivel) {
          final valor = (fila['valor'] as num?)?.toDouble() ?? 0.0;
          if (valor > 0) {
            suma += valor;
            conteo++;
          }
          final sistemasFila =
              (fila['sistemas'] as List<dynamic>?)
                  ?.map((s) => s.toString())
                  .toList() ??
              [];
          sistemas.addAll(sistemasFila);
          final obs = fila['observaciones'] as String?;
          if (obs != null && obs.isNotEmpty) {
            observaciones.add(obs);
          }
        }

        final double promedio = (conteo > 0) ? (suma / conteo) : 0.0;
        final hallazgos =
            observaciones.isNotEmpty
                ? '- ${observaciones.join('\n- ')}'
                : 'Sin observaciones';

        nivelesData[nivel] = NivelEvaluacion(
          valor: promedio,
          interpretacion: interpretacion(
            benchmarkData,
            comp.nombre,
            nivel,
            promedio,
          ),
          benchmarkPorCargo: benchmarkPorCargo(
            benchmarkData,
            comp.nombre,
            nivel,
          ),
          obs: hallazgos,
          sistemasSeleccionados: sistemas.toList(),
        );
      }

      final benchmarkGeneral =
          benchmarkData.firstWhere(
            (item) =>
                item['BENCHMARK DE COMPORTAMIENTOS'] != null &&
                item['BENCHMARK DE COMPORTAMIENTOS']
                    .toString()
                    .toLowerCase()
                    .contains(comportamientoEnJson(comp.nombre).toLowerCase()),
            orElse: () => {},
          )['BENCHMARK DE COMPORTAMIENTOS'] ??
          'Benchmark no disponible';

      reporteData.add(
        ReporteComportamiento(
          nombre: comp.nombre,
          benchmarkGeneral: benchmarkGeneral,
          niveles: nivelesData,
        ),
      );
    }

    return reporteData;
  }
}
