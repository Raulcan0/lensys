class OpcionMultiple implements Comparable<OpcionMultiple> {
  final String etiqueta;
  final int valor;

  const OpcionMultiple._(this.etiqueta, this.valor);

  // Escala ordinal consistente (0–5)
  static const OpcionMultiple f = OpcionMultiple._('F', 0);
  static const OpcionMultiple d = OpcionMultiple._('D', 1);
  static const OpcionMultiple c = OpcionMultiple._('C', 2);
  static const OpcionMultiple b = OpcionMultiple._('B', 3);
  static const OpcionMultiple a = OpcionMultiple._('A', 4);
  static const OpcionMultiple aPlus = OpcionMultiple._('A+', 5);

  static const List<OpcionMultiple> valores = [f, d, c, b, a, aPlus];

  static const int minValor = 0;
  static const int maxValor = 5;

  // ========================
  // LOOKUPS OPTIMIZADOS
  // ========================

  static final Map<String, OpcionMultiple> _byEtiqueta = {
    for (final o in valores) o.etiqueta: o,
  };

  static final Map<int, OpcionMultiple> _byValor = {
    for (final o in valores) o.valor: o,
  };

  static String _norm(String s) => s.trim().toUpperCase();

  // ========================
  // FACTORIES SEGURAS
  // ========================

  static OpcionMultiple? tryFromEtiqueta(String? etiqueta) {
    if (etiqueta == null) return null;
    return _byEtiqueta[_norm(etiqueta)];
  }

  static OpcionMultiple fromEtiqueta(
    String etiqueta, {
    OpcionMultiple fallback = f,
  }) {
    return tryFromEtiqueta(etiqueta) ?? fallback;
  }

  static OpcionMultiple? tryFromValor(int? valor) {
    if (valor == null) return null;
    return _byValor[valor];
  }

  static OpcionMultiple fromValor(int valor, {OpcionMultiple fallback = f}) {
    return _byValor[valor] ?? fallback;
  }

  // ========================
  // UTILIDADES DE NEGOCIO
  // ========================

  /// Normaliza a rango 0–1 (útil para cálculos)
  double get normalizado => valor / maxValor;

  /// Porcentaje directo 0–100
  double get porcentaje => normalizado * 100;

  /// Considera aprobado desde B hacia arriba
  bool get isAprobado => valor >= b.valor;

  /// Nivel alto (A o A+)
  bool get isAlto => valor >= a.valor;

  /// Nivel crítico (F o D)
  bool get isCritico => valor <= d.valor;

  // ========================
  // COMPARABLE (orden natural)
  // ========================

  @override
  int compareTo(OpcionMultiple other) => valor.compareTo(other.valor);

  bool operator <(OpcionMultiple other) => valor < other.valor;
  bool operator <=(OpcionMultiple other) => valor <= other.valor;
  bool operator >(OpcionMultiple other) => valor > other.valor;
  bool operator >=(OpcionMultiple other) => valor >= other.valor;

  // ========================
  // SERIALIZACIÓN
  // ========================

  Map<String, dynamic> toJson() => {'etiqueta': etiqueta, 'valor': valor};

  factory OpcionMultiple.fromJson(Map<String, dynamic> json) {
    final etiqueta = json['etiqueta'];
    final valor = json['valor'];

    final byEtiqueta = tryFromEtiqueta(etiqueta);
    if (byEtiqueta != null) return byEtiqueta;

    final byValor = tryFromValor(valor);
    if (byValor != null) return byValor;

    return f;
  }

  // ========================
  // OVERRIDES
  // ========================

  @override
  String toString() => etiqueta;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is OpcionMultiple && valor == other.valor;

  @override
  int get hashCode => valor.hashCode;
}
