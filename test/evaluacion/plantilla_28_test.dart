import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lensys/evaluacion/domain/models/principio_json.dart';
import 'package:lensys/evaluacion/domain/modelo_evaluacion.dart';
import 'package:lensys/evaluacion/domain/shingo_catalogo.dart';

Map<String, dynamic> _plantilla() =>
    jsonDecode(
          File(
            'test/fixtures/plantilla_28_comportamientos.json',
          ).readAsStringSync(),
        )
        as Map<String, dynamic>;

void main() {
  test('la plantilla de 28 comportamientos se carga completa', () {
    final m = ModeloPersonalizadoParser.parse(_plantilla());
    expect(m.dimensiones, ['1', '2', '3']);
    expect(m.principios, hasLength(10));
    expect(m.comportamientos, hasLength(28));
    expect(m.totalComportamientos('1'), 6);
    expect(m.totalComportamientos('2'), 14);
    expect(m.totalComportamientos('3'), 8);
    // 28 comportamientos x 3 niveles.
    expect(m.todasLasFilas, hasLength(84));
    // Mismos pesos que el modelo estándar: las dimensiones coinciden.
    for (final id in m.dimensiones) {
      expect(m.nombresDimension[id], ShingoCatalogo.porId(id)!.nombre);
    }
  });

  test('el nivel 0 de la escala llega a la pantalla de calificación', () {
    final m = ModeloPersonalizadoParser.parse(_plantilla());
    final p = PrincipioJson.fromJson(m.filas('1').first);
    expect(
      p.calificaciones['C0'],
      'Nivel 0 (0%): No se observa: no hay evidencia del comportamiento',
    );
    expect(p.calificaciones['C1'], startsWith('Nivel 1 (1-20%)'));
    expect(p.calificaciones['C5'], startsWith('Nivel 5 (81-100%)'));
  });

  test('la escala acepta 0..5 y exige 1..5', () {
    final fuera = _plantilla();
    ((fuera['escala'] as Map)['niveles'] as List).first['nivel'] = 6;
    expect(
      () => ModeloPersonalizadoParser.parse(fuera),
      throwsA(isA<FormatException>()),
    );

    final sinCero = _plantilla();
    ((sinCero['escala'] as Map)['niveles'] as List).removeAt(0);
    final m = ModeloPersonalizadoParser.parse(sinCero);
    expect(
      PrincipioJson.fromJson(m.filas('1').first).calificaciones,
      isNot(contains('C0')),
    );
  });
}
