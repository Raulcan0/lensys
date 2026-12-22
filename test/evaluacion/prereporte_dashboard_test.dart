import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lensys/evaluacion/application/repositorios.dart';
import 'package:lensys/evaluacion/data/prediagnostico_repository.dart';
import 'package:lensys/evaluacion/domain/models/empresa.dart';
import 'package:lensys/evaluacion/presentation/screens/prereporte_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Repositorio falso: devuelve un prereporte listo sin tocar Supabase.
class _RepoFalso extends PrediagnosticoRepository {
  _RepoFalso(this.resultado);
  final Map<String, dynamic> resultado;

  @override
  Future<EstadoPrediagnostico> estado(String empresaId) async =>
      EstadoPrediagnostico(estado: 'listo', resultado: resultado);

  @override
  Future<List<Map<String, dynamic>>> hallazgosDiagnostico(String e) async => [
    {
      'comportamiento': 'Soporte',
      'cargo': 'Gerente',
      'tipo': 'fortaleza',
      'titulo': 'Plan de desarrollo al día',
      'descripcion': 'Revisa el PDI con su equipo cada mes.',
      'evidencia': 'PDI firmado',
    },
  ];
}

void main() {
  testWidgets('el dashboard del prereporte muestra todas las pestañas', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final resultado =
        jsonDecode(
              File('test/fixtures/prereporte_ejemplo.json').readAsStringSync(),
            )
            as Map<String, dynamic>;
    t.view.physicalSize = const Size(1200, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final empresa = Empresa(
      id: 'e1',
      nombre: 'Empresa de prueba',
      tamano: 'Grande',
      empleadosTotal: 100,
      empleadosAsociados: const [],
      unidades: '',
      areas: 1,
      sector: '',
      createdAt: DateTime(2026),
    );
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          prediagnosticoRepositoryProvider.overrideWithValue(
            _RepoFalso(resultado),
          ),
        ],
        child: MaterialApp(home: PrereporteScreen(empresa: empresa)),
      ),
    );
    // La carga intenta sincronizar con Supabase (falla en la prueba y se
    // ignora); se espera a que aparezca el dashboard.
    for (
      var i = 0;
      i < 50 && find.text('% obtenido por dimensión').evaluate().isEmpty;
      i++
    ) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('% obtenido por dimensión'), findsOneWidget);
    expect(
      find.text('Pre-score vs niveles Bronce · Plata · Shingo Prize'),
      findsOneWidget,
    );
    // Recorre las 8 páginas y verifica que ninguna falle al dibujarse.
    final ctrl = t.widget<TabBar>(find.byType(TabBar)).controller!;
    expect(ctrl.length, 8);
    for (var i = 1; i < ctrl.length; i++) {
      ctrl.index = i;
      await t.pump(const Duration(milliseconds: 600));
      expect(t.takeException(), isNull, reason: 'pestaña $i');
    }
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    expect(
      find.text('Banco de preguntas para el diagnóstico presencial'),
      findsOneWidget,
    );
    // La síntesis de la página (al final de la lista).
    final sintesis = find.textContaining(
      'Hallazgo de Guía presencial',
      findRichText: true,
    );
    await t.scrollUntilVisible(
      sintesis,
      400,
      scrollable:
          find
              .byWidgetPredicate(
                (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
              )
              .last,
    );
    expect(sintesis, findsWidgets);
    // Los filtros se comparten: al elegir una dimensión aparece "Quitar filtros".
    ctrl.index = 6;
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    expect(find.text('Principales gaps (severidad 1–5)'), findsOneWidget);
    await t.tap(find.widgetWithText(ChoiceChip, 'Oportunidad'));
    await t.pump();
    expect(find.text('Quitar filtros'), findsOneWidget);
    // Cultura muestra la encuesta del fixture.
    ctrl.index = 5;
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    expect(find.text('Media por pregunta y año (1–5)'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
