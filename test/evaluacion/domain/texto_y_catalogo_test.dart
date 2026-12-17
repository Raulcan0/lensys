import 'package:flutter_test/flutter_test.dart';
import 'package:lensys/evaluacion/domain/shingo_catalogo.dart';
import 'package:lensys/evaluacion/domain/texto.dart';

void main() {
  test('parseSistemas acepta lista, JSON y CSV', () {
    expect(parseSistemas(null), isEmpty);
    expect(parseSistemas([' A ', '', 'B']), ['A', 'B']);
    expect(parseSistemas('["A", "B"]'), ['A', 'B']);
    expect(parseSistemas('A, B ,'), ['A', 'B']);
    expect(parseSistemas(5), ['5']);
  });

  test('normalizadores de texto', () {
    expect('hola MUNDO  x'.titleCase(), 'Hola Mundo X');
    expect(normalizarTitulo('  liderar con humildad '), 'Liderar Con Humildad');
    expect(normalizarParaComparar('  Gestión  Visual! '), 'gestion visual');
    expect(normalizarBenchmark('Soporte: Ayudar.'), 'soporte: ayudar ');
    expect(numeroDeDimension('d2'), '2');
    expect(numeroDeDimension('x'), '');
  });

  test('catálogo de dimensiones', () {
    expect(ShingoCatalogo.totalComportamientos('1'), 6);
    expect(ShingoCatalogo.totalComportamientos('2'), 14);
    expect(ShingoCatalogo.totalComportamientos('3'), 8);
    expect(ShingoCatalogo.totalComportamientos('9'), 1);
    expect(ShingoCatalogo.nombrePorId('2'), 'MEJORA CONTINUA');
    expect(ShingoCatalogo.nombrePorId('x'), 'DIMENSIÓN DESCONOCIDA');
    expect(ShingoCatalogo.claveRutaPorId('3'), 'alineamiento_empresarial');
    expect(ShingoCatalogo.claveRutaPorId('x'), 'desconocida');
    expect(ShingoCatalogo.claveInternaDesde('d3'), 'Dimensión 3');
    expect(ShingoCatalogo.claveInternaDesde('7'), 'Dimensión 1');
    expect(ShingoCatalogo.claveInternaDeIdDimension('2'), 'Dimensión 2');
    expect(ShingoCatalogo.claveInternaDeIdDimension('d2'), 'Dimensión 1');
    expect(ShingoCatalogo.comportamientos, hasLength(28));
    expect(
      ShingoCatalogo.sistemasRecomendadosPorComportamiento.keys.toSet(),
      ShingoCatalogo.comportamientos.toSet(),
    );
    expect(ShingoCatalogo.principios, hasLength(10));
    final total = ShingoCatalogo.dimensiones
        .expand((d) => d.puntosPorNivel.values)
        .fold<double>(0, (a, b) => a + b);
    expect(total, 800);
  });
}
