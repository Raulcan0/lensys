import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lensys/evaluacion/domain/models/principio_json.dart';
import 'package:lensys/evaluacion/domain/modelo_evaluacion.dart';
import 'package:lensys/evaluacion/domain/nivel.dart';
import 'package:lensys/evaluacion/domain/reporte_builder.dart';
import 'package:lensys/evaluacion/domain/scoring_service.dart';

Map<String, dynamic> _ejemplo() =>
    jsonDecode(
          File(
            'test/fixtures/evaluacion_personalizada.json',
          ).readAsStringSync(),
        )
        as Map<String, dynamic>;

/// Valida y devuelve el mensaje del error.
String _error(Object? json) {
  try {
    ModeloPersonalizadoParser.parse(json);
  } on FormatException catch (e) {
    return e.message;
  }
  fail('Se esperaba FormatException');
}

void main() {
  group('JSON personalizado de ejemplo', () {
    final modelo = ModeloPersonalizadoParser.parse(_ejemplo());

    test('estructura dimensión -> principio -> comportamiento', () {
      expect(modelo.esPersonalizado, isTrue);
      expect(modelo.dimensiones, ['1']);
      expect(modelo.nombresDimension['1'], 'IMPULSORES CULTURALES');
      expect(modelo.principios, ['Respetar a Cada Individuo']);
      expect(modelo.comportamientos, [
        'Soporte',
        'Reconocimiento',
        'Comunidad',
      ]);
      expect(modelo.totalComportamientos('1'), 3);
      expect(modelo.filas('2'), isEmpty);
      // 3 comportamientos x 3 niveles.
      expect(modelo.filas('1'), hasLength(9));
    });

    test('las filas se leen igual que las de t1..t3.json', () {
      final filas = modelo.filas('1').map(PrincipioJson.fromJson).toList();
      final soporteGerente = filas.firstWhere(
        (p) =>
            p.benchmarkComportamiento.startsWith('Soporte:') &&
            p.nivel == Nivel.gerente.nivelJson,
      );
      expect(soporteGerente.nombre, 'Respetar a Cada Individuo');
      expect(
        soporteGerente.benchmarkComportamiento,
        'Soporte: Invertimos en el desarrollo de todos y los alentamos a '
        'maximizar su potencial.',
      );
      expect(soporteGerente.preguntas.split('\n'), hasLength(2));
      expect(soporteGerente.preguntas, startsWith('- Muéstreme el plan'));
      expect(
        soporteGerente.evidencia,
        contains('Matriz de habilidades actualizada'),
      );
      expect(
        soporteGerente.calificaciones['C1'],
        'Nivel 1 (0-20%): Infrecuente, iniciado, apático, aislado',
      );
      expect(
        soporteGerente.calificaciones['C5'],
        startsWith('Nivel 5 (81-100%)'),
      );
      expect(
        Nivel.normalizarCargoJson(
          filas.firstWhere((p) => p.nivel.contains('MIEMBRO')).nivel,
        ),
        'MIEMBRO',
      );
    });

    test('el reporte encuentra el comportamiento personalizado', () {
      final raw = [
        {
          'dimension_id': '1',
          'principio': 'Respetar a Cada Individuo',
          'comportamiento': 'Reconocimiento',
          'cargo_raw': 'Gerente',
          'valor': 4,
          'sistemas': ['Reconocimiento'],
          'observaciones': 'ok',
        },
      ];
      final r = ReporteBuilder.construir(
        raw: raw,
        dimensiones: ScoringService.procesarDimensiones(raw),
        benchmarkData: modelo.todasLasFilas,
      );
      final g = r.single.niveles['G']!;
      expect(r.single.benchmarkGeneral, startsWith('Reconocimiento: Honramos'));
      expect(g.interpretacion, startsWith('Nivel 4 (61-80%)'));
      expect(
        g.benchmarkPorCargo,
        'Honramos las contribuciones de cada empleado.',
      );
    });

    test('avance con el total de comportamientos del modelo', () {
      expect(
        ScoringService.progresoDimension(
          3,
          '1',
          totalComportamientos: modelo.totalComportamientos('1'),
        ),
        1.0,
      );
    });
  });

  group('validación', () {
    test('sin escala usa la escala por defecto', () {
      final json = _ejemplo()..remove('escala');
      final m = ModeloPersonalizadoParser.parse(json);
      expect(
        m.filas('1').first['C3'],
        ModeloPersonalizadoParser.escalaPorDefecto[3],
      );
    });

    test('errores claros con la ruta del dato', () {
      expect(_error([]), contains('objeto'));
      expect(_error({'dimensiones': []}), contains('dimensiones'));

      final idMalo = _ejemplo();
      (idMalo['dimensiones'] as List).first['id'] = '7';
      expect(_error(idMalo), contains('debe ser 1, 2 o 3'));

      final sinNombre = _ejemplo();
      ((((sinNombre['dimensiones'] as List).first['principios'] as List)
                          .first['comportamientos']
                      as List)
                  .first
              as Map)
          .remove('nombre');
      expect(
        _error(sinNombre),
        contains('dimensiones[0].principios[0].comportamientos[0].nombre'),
      );

      final repetido = _ejemplo();
      final comps =
          ((repetido['dimensiones'] as List).first['principios'] as List)
                  .first['comportamientos']
              as List;
      comps[1]['nombre'] = 'soporte';
      expect(_error(repetido), contains('repetido'));

      final nivelMalo = _ejemplo();
      final evaluacion =
          (((nivelMalo['dimensiones'] as List).first['principios'] as List)
                          .first['comportamientos']
                      as List)
                  .first['evaluacion']
              as Map;
      evaluacion['directores'] = evaluacion.remove('gerentes');
      expect(_error(nivelMalo), contains('"directores" no reconocido'));

      final escalaIncompleta = _ejemplo();
      ((escalaIncompleta['escala'] as Map)['niveles'] as List).removeLast();
      expect(_error(escalaIncompleta), contains('niveles 1 a 5'));
    });

    test('dimensiones en otro orden quedan como 1, 2, 3', () {
      final base = _ejemplo();
      final d1 = (base['dimensiones'] as List).first as Map<String, dynamic>;
      final d3 = jsonDecode(jsonEncode(d1)) as Map<String, dynamic>;
      d3['id'] = '3';
      d3['nombre'] = 'ALINEAMIENTO';
      // Nombres de comportamiento únicos en todo el modelo.
      for (final c
          in (d3['principios'] as List).first['comportamientos'] as List) {
        c['nombre'] = '${c['nombre']} 3';
      }
      base['dimensiones'] = [d3, d1];
      final m = ModeloPersonalizadoParser.parse(base);
      expect(m.dimensiones, ['1', '3']);
    });
  });
}
