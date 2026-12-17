import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lensys/evaluacion/application/evaluacion_context.dart';
import 'package:lensys/evaluacion/application/repositorios.dart';
import 'package:lensys/evaluacion/application/shingo_resultados.dart';
import 'package:lensys/evaluacion/application/tabla_datos.dart';
import 'package:lensys/evaluacion/data/evaluacion_cache_repository.dart';
import 'package:lensys/evaluacion/domain/models/empresa.dart';
import 'package:shared_preferences/shared_preferences.dart';

ProviderContainer _contenedor() {
  final c = ProviderContainer(
    overrides: [
      // Sin Supabase: la cache solo usa SharedPreferences en memoria.
      evaluacionCacheProvider.overrideWithValue(EvaluacionCacheService()),
    ],
  );
  addTearDown(c.dispose);
  return c;
}

Future<void> _calificar(
  ProviderContainer c, {
  required String cargo,
  required int valor,
  List<String> sistemas = const ['Medición'],
  String observaciones = 'obs',
}) {
  return c
      .read(tablaDatosProvider.notifier)
      .actualizarDato(
        'asoc1',
        dimension: 'Dimensión 1',
        principio: 'Respetar A Cada Individuo',
        comportamiento: 'Soporte',
        cargo: cargo,
        valor: valor,
        sistemas: sistemas,
        dimensionId: '1',
        asociadoId: 'asoc1',
        observaciones: observaciones,
      );
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('TablaDatosNotifier', () {
    test('actualizarDato inserta, actualiza y avisa', () async {
      final c = _contenedor();
      expect(c.read(tablaDatosProvider).version, 0);

      await _calificar(c, cargo: 'Ejecutivo', valor: 3);
      var filas = c.read(tablaDatosProvider).tabla['Dimensión 1']!['asoc1']!;
      expect(filas, hasLength(1));
      expect(filas.single['valor'], 3);
      expect(c.read(tablaDatosProvider).version, 1);

      // Misma fila (cargo por palabra clave): actualiza y conserva sistemas
      // y observaciones si llegan vacíos.
      await _calificar(
        c,
        cargo: 'EJECUTIVO',
        valor: 5,
        sistemas: const [],
        observaciones: ' ',
      );
      filas = c.read(tablaDatosProvider).tabla['Dimensión 1']!['asoc1']!;
      expect(filas, hasLength(1));
      expect(filas.single['valor'], 5);
      expect(filas.single['sistemas'], ['Medición']);
      expect(filas.single['observaciones'], 'obs');
      expect(c.read(tablaDatosProvider).version, 2);

      // Otro cargo: fila nueva.
      await _calificar(c, cargo: 'Gerente', valor: 2);
      filas = c.read(tablaDatosProvider).tabla['Dimensión 1']!['asoc1']!;
      expect(filas, hasLength(2));

      // Se guardó en la cache con la misma clave de siempre.
      final prefs = await SharedPreferences.getInstance();
      final guardado = jsonDecode(prefs.getString('tabla_datos')!) as Map;
      expect((guardado['Dimensión 1'] as Map)['asoc1'], hasLength(2));
    });

    test('cargarDesdeCache no avisa y vaciar sí', () async {
      final c = _contenedor();
      await _calificar(c, cargo: 'Miembro', valor: 4);

      final otro = _contenedor();
      await otro.read(tablaDatosProvider.notifier).cargarDesdeCache();
      expect(otro.read(tablaDatosProvider).version, 0);
      expect(
        otro.read(tablaDatosProvider).tabla['Dimensión 1']!['asoc1'],
        hasLength(1),
      );

      await otro.read(tablaDatosProvider.notifier).vaciar();
      expect(otro.read(tablaDatosProvider).version, 1);
      expect(
        otro.read(tablaDatosProvider).tabla.values.every((m) => m.isEmpty),
        isTrue,
      );
    });
  });

  test('ShingoNotifier guarda y carga desde cache', () async {
    final c = _contenedor();
    final shingo = c.read(shingoProvider.notifier);
    expect(shingo.tabla.keys, hasLength(5));

    shingo.tabla['calidad']!.calificacion = 4;
    shingo.tabla['calidad']!.subcategorias['x'] = shingo.tabla['entregas']!;
    await shingo.guardar();
    expect(c.read(shingoProvider).version, 1);

    shingo.reiniciar();
    expect(shingo.tabla['calidad']!.calificacion, 0);

    await shingo.cargar();
    expect(shingo.tabla['calidad']!.calificacion, 4);
    expect(shingo.tabla['calidad']!.subcategorias.keys, ['x']);
  });

  test('EvaluacionContext guarda la empresa seleccionada', () {
    final c = _contenedor();
    expect(c.read(evaluacionContextProvider).empresaActual, isNull);
    final empresa = Empresa(
      id: 'e1',
      nombre: 'ACME',
      tamano: 'Mediana',
      empleadosTotal: 10,
      empleadosAsociados: const [],
      unidades: '1',
      areas: 1,
      sector: 'x',
      createdAt: DateTime(2026),
    );
    c.read(evaluacionContextProvider.notifier).seleccionarEmpresa(empresa);
    expect(c.read(evaluacionContextProvider).empresaActual?.id, 'e1');
    expect(c.read(evaluacionContextProvider).dimension, '');
  });
}
