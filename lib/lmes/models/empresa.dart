class Empresa {
  final String id; // 🔥 UUID SIEMPRE STRING
  final String nombre;
  final int totalEmpleados;

  Empresa({
    required this.id,
    required this.nombre,
    required this.totalEmpleados,
  });

  factory Empresa.fromMap(Map<String, dynamic> map) {
    return Empresa(
      id: map['id'].toString(),
      nombre: map['nombre'],
      totalEmpleados: map['empleados_total'] ?? 0,
    );
  }
}
