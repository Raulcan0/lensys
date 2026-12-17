class Evaluacion {
  final String id;
  final String empresaId;
  final DateTime createdAt;
  final double total;

  Evaluacion({
    required this.id,
    required this.empresaId,
    required this.createdAt,
    required this.total,
  });

  factory Evaluacion.fromMap(Map<String, dynamic> map) {
    return Evaluacion(
      id: map['id'].toString(),
      empresaId: map['empresa_id'].toString(),
      createdAt: DateTime.parse(map['created_at']),
      total: (map['total'] as num).toDouble(),
    );
  }
}
