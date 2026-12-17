class LmesWeightedRow {
  final String seccion;
  final int puntosPosibles;
  final int puntosPonderados;
  final int puntosReales;
  final double factor;

  const LmesWeightedRow({
    required this.seccion,
    required this.puntosPosibles,
    required this.puntosPonderados,
    this.puntosReales = 0,
    this.factor = 0,
  });

  int get diferencia => puntosPosibles - puntosPonderados;

  double get cumplimientoPorcentaje {
    if (puntosPosibles == 0) return 0;
    return (puntosPonderados / puntosPosibles) * 100;
  }

  double get diferenciaPorcentaje {
    if (puntosPosibles == 0) return 0;
    return (diferencia / puntosPosibles) * 100;
  }
}
