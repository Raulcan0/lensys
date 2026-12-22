import 'package:flutter_test/flutter_test.dart';
import 'package:lensys/evaluacion/domain/scoring_service.dart';

Map<String, dynamic> _fila(String cargo, int valor, List<String> sistemas) => {
  'cargo_raw': cargo,
  'valor': valor,
  'sistemas': sistemas,
};

void main() {
  test('un sistema agregado al catálogo aparece en el gráfico', () {
    final r = ScoringService.datosBarrasSistemas(
      [
        _fila('Ejecutivo', 4, ['Medición de Clima']),
        _fila('Gerente', 2, ['Medición de Clima']),
      ],
      sistemasOrdenados: ['EHS', 'Medición', 'Medición de Clima'],
    );
    expect(r.keys, ['EHS', 'Medición', 'Medición de Clima']);
    expect(r['Medición de Clima'], {'E': 4.0, 'G': 2.0, 'M': 0.0});
    // No se mezcla con "Medición" por coincidencia parcial.
    expect(r['Medición'], {'E': 0.0, 'G': 0.0, 'M': 0.0});
  });

  test(
    'ignora mayúsculas y acentos, y cuenta cada sistema una vez por fila',
    () {
      final r = ScoringService.datosBarrasSistemas(
        [
          _fila('Miembro', 3, ['ehs', 'EHS']),
          _fila('Miembro', 5, ['Medicion']),
        ],
        sistemasOrdenados: ['EHS', 'Medición'],
      );
      expect(r['EHS']!['M'], 3.0);
      expect(r['Medición']!['M'], 5.0);
    },
  );

  test('sistemas que ya no están en el catálogo se agregan al final', () {
    final r = ScoringService.datosBarrasSistemas(
      [
        _fila('Gerente', 4, ['Sistema Renombrado']),
      ],
      sistemasOrdenados: ['EHS'],
    );
    expect(r.keys, ['EHS', 'Sistema Renombrado']);
    expect(r['Sistema Renombrado']!['G'], 4.0);
  });

  test('las calificaciones en 0 no bajan el promedio', () {
    final r = ScoringService.datosBarrasSistemas(
      [
        _fila('Ejecutivo', 0, ['EHS']),
        _fila('Ejecutivo', 4, ['EHS']),
      ],
      sistemasOrdenados: ['EHS'],
    );
    expect(r['EHS']!['E'], 4.0);
  });
}
