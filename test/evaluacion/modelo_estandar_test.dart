import 'package:flutter_test/flutter_test.dart';
import 'package:lensys/evaluacion/data/modelo_evaluacion_repository.dart';
import 'package:lensys/evaluacion/domain/shingo_catalogo.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('el modelo estándar sale de assets/diagnostico/t1..t3.json', () async {
    final modelo = await ModeloEvaluacionRepository().estandar();
    expect(modelo.esPersonalizado, isFalse);
    expect(modelo.dimensiones, ['1', '2', '3']);
    expect(modelo.totalComportamientos('1'), 6);
    expect(modelo.totalComportamientos('2'), 14);
    expect(modelo.totalComportamientos('3'), 8);
    expect(modelo.todasLasFilas, hasLength(84));
    expect(
      modelo.comportamientos.toSet(),
      ShingoCatalogo.comportamientos.toSet(),
    );
  });
}
