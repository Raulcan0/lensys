import 'package:lensys/lmes/models/lmes_row.dart';
import 'package:lensys/lmes/models/preguntas.dart';

class LmesService {
  // 🔥 ORDEN OFICIAL (para radar y tabla)
  static const List<String> ordenSecciones = [
    'Sistema de Gestión',
    'Liderazgo Centrado en las Personas',
    'Seguridad y salud ambiental',
    'Mejora de operaciones',
    'Operaciones comerciales',
    'Gestión de la cadena de valor extendida',
    'Resultados de planta',
  ];

  // 🔥 PUNTOS POR SECCIÓN (único lugar donde defines pesos)
  static const Map<String, int> puntosSeccion = {
    'Sistema de Gestión': 150,
    'Liderazgo Centrado en las Personas': 150,
    'Seguridad y salud ambiental': 50,
    'Mejora de operaciones': 200,
    'Operaciones comerciales': 100,
    'Gestión de la cadena de valor extendida': 150,
    'Resultados de planta': 200,
  };

  // 🔥 NORMALIZA nombres (tu JSON viene inconsistente)
  String normalizarSeccion(String s) {
    final clean = s.trim();

    switch (clean) {
      case 'Sistema de Gestión':
        return 'Sistema de Gestión';
      case 'Liderazgo Centrado en las Personas':
        return 'Liderazgo Centrado en las Personas';
      case 'Seguridad y salud ambiental':
        return 'Seguridad y salud ambiental';
      case 'Mejora de operaciones':
        return 'Mejora de operaciones';
      case 'Operaciones comerciales':
        return 'Operaciones comerciales';
      case 'Gestión de la cadena de valor extendida':
        return 'Gestión de la cadena de valor extendida';
      case 'Resultados de planta':
        return 'Resultados de planta';
      default:
        return clean;
    }
  }

  // 🔥 CORE: cálculo desde respuestas (0–5)
  List<LmesWeightedRow> calcularTabla(
    List<double> respuestas, {
    required List<Tema> temas,
  }) {
    if (respuestas.length != temas.length) {
      throw ArgumentError('Respuestas y temas no coinciden');
    }

    final bySection = <String, List<double>>{};

    for (int i = 0; i < respuestas.length; i++) {
      final section = normalizarSeccion(temas[i].seccion);

      bySection
          .putIfAbsent(section, () => <double>[])
          .add(respuestas[i].clamp(0, 5));
    }

    final filas = <LmesWeightedRow>[];

    for (final section in ordenSecciones) {
      final posibles = puntosSeccion[section] ?? 0;
      final answers = bySection[section] ?? [];

      final suma = answers.fold<double>(0, (a, b) => a + b);
      final promedio = answers.isEmpty ? 0 : suma / answers.length;

      final porcentaje = promedio / 5; // 0–1
      final ponderado = (posibles * porcentaje).round();

      filas.add(
        LmesWeightedRow(
          seccion: section,
          puntosPosibles: posibles,
          puntosPonderados: ponderado,
          puntosReales: ponderado,
          factor: porcentaje,
        ),
      );
    }

    // TOTAL
    final totalPosibles = puntosSeccion.values.fold(0, (a, b) => a + b);

    final totalPonderado = filas.fold(0, (a, b) => a + b.puntosPonderados);

    filas.add(
      LmesWeightedRow(
        seccion: 'Total',
        puntosPosibles: totalPosibles,
        puntosPonderados: totalPonderado,
        puntosReales: totalPonderado,
        factor: totalPosibles == 0 ? 0 : totalPonderado / totalPosibles,
      ),
    );

    return filas;
  }

  // 🔥 DATA PARA RADAR (0–100)
  List<double> generarRadar(List<LmesWeightedRow> filas) {
    final mapa = {for (var f in filas) f.seccion: f};

    return ordenSecciones.map((s) {
      final row = mapa[s];
      if (row == null || row.puntosPosibles == 0) return 0.0;

      return (row.puntosPonderados / row.puntosPosibles) * 100;
    }).toList();
  }
}
