import 'package:flutter_test/flutter_test.dart';
import 'package:lensys/evaluacion/domain/models/shingo_result_data.dart';
import 'package:lensys/evaluacion/domain/nivel.dart';
import 'package:lensys/evaluacion/domain/reporte_builder.dart';
import 'package:lensys/evaluacion/domain/scoring_service.dart';
import 'package:lensys/evaluacion/domain/shingo_catalogo.dart';
import 'package:lensys/evaluacion/domain/shingo_resumen.dart';

/// Tabla en memoria de ejemplo ('Dimensión N' -> evaluación -> filas).
TablaDatos _tabla() => {
  'Dimensión 1': {
    'ev1': [
      {
        'principio': 'Respetar',
        'comportamiento': 'Soporte',
        'cargo': 'Ejecutivo',
        'cargo_raw': 'Ejecutivo',
        'valor': 4,
        'sistemas': ['Medición'],
        'observaciones': 'obs1',
      },
      {
        'principio': 'Respetar',
        'comportamiento': 'Soporte',
        'cargo': 'Ejecutivo',
        'cargo_raw': 'Ejecutivo',
        'valor': 3,
        'sistemas': ['Medición', 'EHS'],
        'observaciones': '',
      },
      {
        'principio': 'Respetar',
        'comportamiento': 'Soporte',
        'cargo': 'Gerente',
        'cargo_raw': 'Gerente',
        'valor': 5,
        'sistemas': <String>[],
        'observaciones': 'obs2',
      },
    ],
  },
  'Dimensión 2': {
    'ev1': [
      {
        'principio': 'Buscar',
        'comportamiento': 'Mentalidad',
        'cargo': 'Miembro',
        'cargo_raw': 'Miembro',
        'valor': 2,
        'sistemas': 'A, B',
        'observaciones': '',
      },
    ],
  },
  'Dimensión 3': {},
};

/// Filas planas de la cache, como las recibe el dashboard.
List<Map<String, dynamic>> _raw() => [
  {
    'dimension_id': '1',
    'principio': 'Respetar A Cada Individuo',
    'comportamiento': 'Soporte',
    'cargo_raw': 'Ejecutivo',
    'valor': 4,
    'sistemas': ['Medición'],
    'observaciones': 'o1',
  },
  {
    'dimension_id': '1',
    'principio': 'Respetar A Cada Individuo',
    'comportamiento': 'Soporte',
    'cargo_raw': 'Gerente',
    'valor': 2,
    'sistemas': ['EHS'],
    'observaciones': '',
  },
  {
    'dimension_id': '1',
    'principio': 'Respetar A Cada Individuo',
    'comportamiento': 'Reconocer',
    'cargo_raw': 'Miembro',
    'valor': 0,
    'sistemas': <String>[],
    'observaciones': '',
  },
  {
    'dimension_id': '2',
    'principio': 'Buscar La Perfección',
    'comportamiento': 'Valorar',
    'cargo_raw': 'Miembro',
    'valor': 3,
    'sistemas': ['Gestion visual'],
    'observaciones': '',
  },
];

void main() {
  group('Tabla de resultados', () {
    test('promediosPorDimensionYCargo', () {
      final r = ScoringService.promediosPorDimensionYCargo(_tabla());
      expect(r['1'], {
        'EJECUTIVOS': 3.5,
        'GERENTES': 5.0,
        'MIEMBROS DE EQUIPO': 0.0,
      });
      expect(r['2'], {
        'EJECUTIVOS': 0.0,
        'GERENTES': 0.0,
        'MIEMBROS DE EQUIPO': 2.0,
      });
      expect(r['3']!.values, everyElement(0.0));
    });

    test('totalPuntosGlobal aplica los pesos por dimensión y cargo', () {
      // D1: 3.5/5*125 + 5/5*75 = 162.5 ; D2: 2/5*175 = 70
      expect(ScoringService.totalPuntosGlobal(_tabla()), closeTo(232.5, 1e-9));
    });

    test('promediosParaDetalles', () {
      final r = ScoringService.promediosParaDetalles(_tabla());
      expect(r['Dimensión 1'], {
        'Ejecutivo': 3.5,
        'Gerente': 5.0,
        'Miembro': 0.0,
      });
      expect(r['Dimensión 2']!['Miembro'], 2.0);
    });

    test('promediosDetallePorDimension incluye General y Sistemas', () {
      final dims = [for (final d in ShingoCatalogo.dimensiones) d.nombre];
      final claves = {
        for (final d in ShingoCatalogo.dimensiones) d.nombre: d.claveInterna,
      };
      final r = ScoringService.promediosDetallePorDimension(
        _tabla(),
        dims,
        claves,
      );
      expect(r['IMPULSORES CULTURALES'], {
        'Ejecutivo': 3.5,
        'Gerente': 5.0,
        'Miembro': 0.0,
        'General': 2.83,
        'Sistemas': 0.67,
      });
      expect(r['MEJORA CONTINUA'], {
        'Ejecutivo': 0.0,
        'Gerente': 0.0,
        'Miembro': 2.0,
        'General': 0.67,
        'Sistemas': 0.67,
      });
      expect(r['ALINEAMIENTO EMPRESARIAL']!['General'], 0.0);
    });

    test('resumenPorComportamiento', () {
      final filas = ScoringService.filasDeDimension(_tabla(), 'Dimensión 1');
      final r = ScoringService.resumenPorComportamiento(filas);
      expect(r, hasLength(1));
      final f = r.single;
      expect(f.principio, 'Respetar');
      expect(f.comportamiento, 'Soporte');
      expect(f.textoPromedio('Ejecutivo'), '3.50');
      expect(f.textoPromedio('Gerente'), '5.00');
      expect(f.textoPromedio('Miembro'), '-');
      expect(f.textoSistemas('Ejecutivo'), 'Medición, EHS');
      expect(f.textoSistemas('Gerente'), '-');
      expect(f.textoObservaciones('Ejecutivo'), 'obs1');
      expect(f.textoObservaciones('Gerente'), 'obs2');
      expect(f.textoObservaciones('Miembro'), '-');
    });

    test('progresoDimension', () {
      expect(ScoringService.progresoDimension(3, '1'), 0.5);
      expect(ScoringService.progresoDimension(7, '2'), 0.5);
      expect(ScoringService.progresoDimension(2, 'x'), 2.0);
    });
  });

  group('Dashboard', () {
    test('procesarDimensiones agrupa y promedia', () {
      final dims = ScoringService.procesarDimensiones(_raw());
      expect(dims.map((d) => d.id), ['1', '2']);
      final d1 = dims.first;
      expect(d1.promedioGeneral, 3.0);
      final pri = d1.principios.single;
      expect(pri.promedioGeneral, 3.0);
      final soporte = pri.comportamientos.first;
      expect(soporte.nombre, 'Soporte');
      expect(soporte.promedioEjecutivo, 4.0);
      expect(soporte.promedioGerente, 2.0);
      expect(soporte.promedioMiembro, 0.0);
      expect(soporte.sistemas, ['EHS', 'Medición']);
      expect(soporte.observaciones, 'o1');
      expect(pri.comportamientos[1].observaciones, isNull);
    });

    test('datosMultiring usa el nombre de la dimensión', () {
      final dims = ScoringService.procesarDimensiones(_raw());
      expect(ScoringService.datosMultiring(dims), {
        'IMPULSORES CULTURALES': 3.0,
        'MEJORA CONTINUA': 3.0,
      });
    });

    test('puntosPrincipioRol', () {
      final dims = ScoringService.procesarDimensiones(_raw());
      final puntos = ScoringService.puntosPrincipioRol(dims, _raw());
      expect(
        puntos.map((p) => [p.x, p.y, p.nivel]).toList(),
        [
          [4.0, 1.0, Nivel.ejecutivo],
          [2.0, 1.0, Nivel.gerente],
          [3.0, 3.0, Nivel.miembro],
        ],
      );
    });

    test('datosBarrasAgrupadas no deja que "Valor" tome los datos de "Valorar"', () {
      final dims = ScoringService.procesarDimensiones(_raw());
      final r = ScoringService.datosBarrasAgrupadas(dims);
      expect(r.keys, ShingoCatalogo.comportamientos);
      expect(r['Soporte'], [4.0, 2.0, 0.0]);
      expect(r['Valorar'], [0.0, 0.0, 3.0]);
      expect(r['Valor'], [0.0, 0.0, 0.0]);
      expect(r['Medida'], [0.0, 0.0, 0.0]);
    });

    test('datosBarrasSistemas promedia por sistema y nivel', () {
      final r = ScoringService.datosBarrasSistemas(_raw());
      expect(r.keys, ShingoCatalogo.sistemas);
      expect(r['Medición'], {'E': 4.0, 'G': 0.0, 'M': 0.0});
      expect(r['EHS'], {'E': 0.0, 'G': 2.0, 'M': 0.0});
      expect(r['Gestión Visual'], {'E': 0.0, 'G': 0.0, 'M': 3.0});
      expect(r['Ambiental'], {'E': 0.0, 'G': 0.0, 'M': 0.0});
    });
  });

  test('ReporteBuilder.construir', () {
    final benchmark = <Map<String, dynamic>>[
      {
        'BENCHMARK DE COMPORTAMIENTOS': 'Soporte: texto',
        'NIVEL': 'EJECUTIVO',
        'BENCHMARK POR NIVEL': 'bench E',
        'C4': 'interp C4',
      },
    ];
    final dims = ScoringService.procesarDimensiones(_raw());
    final r = ReporteBuilder.construir(
      raw: _raw(),
      dimensiones: dims,
      benchmarkData: benchmark,
    );
    expect(r.map((c) => c.nombre), ['Soporte', 'Reconocer', 'Valorar']);
    final soporte = r.first;
    expect(soporte.benchmarkGeneral, 'Soporte: texto');
    expect(soporte.niveles['E']!.valor, 4.0);
    expect(soporte.niveles['E']!.interpretacion, 'interp C4');
    expect(soporte.niveles['E']!.benchmarkPorCargo, 'bench E');
    expect(soporte.niveles['E']!.obs, '- o1');
    expect(soporte.niveles['E']!.sistemasSeleccionados, ['Medición']);
    expect(
      soporte.niveles['G']!.interpretacion,
      'Interpretación no encontrada para Soporte - G - C2',
    );
    expect(
      soporte.niveles['G']!.benchmarkPorCargo,
      'Benchmark no encontrado para Soporte - G',
    );
    expect(soporte.niveles['M']!.obs, 'Sin observaciones');
    expect(r[1].benchmarkGeneral, 'Benchmark no disponible');
    expect(ReporteBuilder.calificacionDesdePromedio(0), 'C1');
    expect(ReporteBuilder.calificacionDesdePromedio(4.01), 'C5');
  });

  test('ShingoResumenService.generarResumen', () {
    final hojas = {
      'calidad': ShingoResultData(calificacion: 5),
      'entregas': ShingoResultData(
        subcategorias: {
          'a': ShingoResultData(calificacion: 0),
          'b': ShingoResultData(calificacion: 5),
        },
      ),
    };
    final r = ShingoResumenService.generarResumen(hojas);
    expect(r.map((e) => e.categoria), [
      'calidad',
      'entregas > a',
      'entregas > b',
      'TOTAL',
    ]);
    expect(r[0].puntos, closeTo(200 / 3, 1e-9));
    expect(r[0].porcentaje, closeTo(100, 1e-9));
    expect(r[1].puntos, 0);
    expect(r.last.puntos, closeTo(400 / 3, 1e-9));
    expect(r.last.porcentaje, closeTo(200 / 3, 1e-9));
    expect(r.last.esTotal, isTrue);
    expect(ShingoResumenService.generarResumen({}).single.puntos, 0);
  });
}
