class DetalleEvaluacion {
  final String id;
  final String evaluacionId;
  final String comportamientoId;
  final int nivel;
  final int calificacion;
  final String observacion;
  final List<String> sistemas;

  DetalleEvaluacion({
    required this.id,
    required this.evaluacionId,
    required this.comportamientoId,
    required this.nivel,
    required this.calificacion,
    required this.observacion,
    required this.sistemas,
  });
}
