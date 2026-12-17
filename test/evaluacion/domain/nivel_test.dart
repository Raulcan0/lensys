import 'package:flutter_test/flutter_test.dart';
import 'package:lensys/evaluacion/domain/nivel.dart';

void main() {
  group('Nivel.desdeCargoConDefault (tablas de resultados)', () {
    test('reconoce miembro y gerente; lo demás es ejecutivo', () {
      expect(Nivel.desdeCargoConDefault('Miembro'), Nivel.miembro);
      expect(Nivel.desdeCargoConDefault('MIEMBRO DE EQUIPO'), Nivel.miembro);
      expect(Nivel.desdeCargoConDefault('Gerente'), Nivel.gerente);
      expect(Nivel.desdeCargoConDefault('EJECUTIVO'), Nivel.ejecutivo);
      expect(Nivel.desdeCargoConDefault(''), Nivel.ejecutivo);
      expect(Nivel.desdeCargoConDefault('Director'), Nivel.ejecutivo);
    });

    test('miembro tiene prioridad sobre gerente', () {
      expect(Nivel.desdeCargoConDefault('gerente miembro'), Nivel.miembro);
    });
  });

  test('Nivel.desdeCargo (dashboard y reportes)', () {
    expect(Nivel.desdeCargo(' Ejecutivo '), Nivel.ejecutivo);
    expect(Nivel.desdeCargo('gerente ejecutivo'), Nivel.ejecutivo);
    expect(Nivel.desdeCargo('GERENTE'), Nivel.gerente);
    expect(Nivel.desdeCargo('Miembro'), Nivel.miembro);
    expect(Nivel.desdeCargo('Director'), isNull);
  });

  test('Nivel.desdeCargoAsociado usa coincidencia exacta en mayúsculas', () {
    expect(Nivel.desdeCargoAsociado('ejecutivo'), Nivel.ejecutivo);
    expect(Nivel.desdeCargoAsociado('GERENTE'), Nivel.gerente);
    expect(Nivel.desdeCargoAsociado('MIEMBRO'), Nivel.miembro);
    expect(Nivel.desdeCargoAsociado('Miembro de equipo'), Nivel.miembro);
    expect(Nivel.desdeCargoAsociado('GERENTE GENERAL'), isNull);
  });

  test('Nivel.normalizarCargoJson', () {
    expect(Nivel.normalizarCargoJson('M. Equipo'), 'MIEMBRO');
    expect(Nivel.normalizarCargoJson('m'), 'MIEMBRO');
    expect(Nivel.normalizarCargoJson('Miembro de equipo'), 'MIEMBRO');
    expect(Nivel.normalizarCargoJson('Gerente'), 'GERENTE');
    expect(Nivel.normalizarCargoJson('ejecutivo'), 'EJECUTIVO');
    expect(Nivel.normalizarCargoJson('director, general.'), 'DIRECTOR GENERAL');
  });

  test('Nivel.normalizarCargoPlural', () {
    expect(Nivel.normalizarCargoPlural('miembro'), 'MIEMBROS DE EQUIPO');
    expect(
      Nivel.normalizarCargoPlural('Miembro  de   equipo'),
      'MIEMBROS DE EQUIPO',
    );
    expect(Nivel.normalizarCargoPlural('gerentes'), 'GERENTES');
  });

  test('cadenas que se usan en cada tabla', () {
    expect(Nivel.values.map((n) => n.etiqueta), [
      'Ejecutivo',
      'Gerente',
      'Miembro',
    ]);
    expect(Nivel.values.map((n) => n.clave), ['E', 'G', 'M']);
    expect(Nivel.values.map((n) => n.plural), [
      'EJECUTIVOS',
      'GERENTES',
      'MIEMBROS DE EQUIPO',
    ]);
    expect(Nivel.values.map((n) => n.nivelJson), [
      'EJECUTIVO',
      'GERENTE',
      'MIEMBRO DE EQUIPO',
    ]);
    expect(Nivel.desdeClave('G'), Nivel.gerente);
    expect(Nivel.desdeClave('X'), isNull);
  });
}
