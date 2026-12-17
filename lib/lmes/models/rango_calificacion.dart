import 'package:lensys/lmes/models/opcion_multiple.dart';

class RangoCalificacion {
  final int min;
  final int max;
  final OpcionMultiple opcion;

  const RangoCalificacion({
    required this.min,
    required this.max,
    required this.opcion,
  });

  bool contiene(int porcentaje) => porcentaje >= min && porcentaje <= max;

  static const List<RangoCalificacion> rangos = [
    RangoCalificacion(min: 0, max: 16, opcion: OpcionMultiple.f),
    RangoCalificacion(min: 17, max: 33, opcion: OpcionMultiple.d),
    RangoCalificacion(min: 34, max: 50, opcion: OpcionMultiple.c),
    RangoCalificacion(min: 51, max: 67, opcion: OpcionMultiple.b),
    RangoCalificacion(min: 68, max: 85, opcion: OpcionMultiple.a),
    RangoCalificacion(min: 86, max: 100, opcion: OpcionMultiple.aPlus),
  ];

  static int _clamp(int v) {
    if (v < 0) return 0;
    if (v > 100) return 100;
    return v;
  }

  static OpcionMultiple desdePorcentaje(int porcentaje) {
    final p = _clamp(porcentaje);

    for (final r in rangos) {
      if (r.contiene(p)) return r.opcion;
    }

    return OpcionMultiple.f; // fallback defensivo
  }

  /// Validación fuerte para evitar gaps o solapamientos
  static bool validarRangos() {
    if (rangos.isEmpty) return false;

    for (int i = 0; i < rangos.length; i++) {
      final r = rangos[i];

      if (r.min > r.max) return false;

      if (i > 0) {
        final prev = rangos[i - 1];

        // Deben ser contiguos sin huecos
        if (r.min != prev.max + 1) return false;
      }
    }

    return rangos.first.min == 0 && rangos.last.max == 100;
  }
}
