/// Nivel (cargo) organizacional que se evalúa en el modelo Shingo.
///
/// En la base de datos conviven varias escrituras del mismo nivel
/// ('EJECUTIVO' en `asociados`, 'Ejecutivo' en `calificaciones`,
/// 'MIEMBRO DE EQUIPO' en los JSON de benchmark, etc.). Los helpers de esta
/// clase reproducen exactamente las reglas de normalización que ya usaba la
/// app en cada pantalla, por eso hay más de un "parser".
enum Nivel {
  ejecutivo,
  gerente,
  miembro;

  /// 'Ejecutivo' | 'Gerente' | 'Miembro' (claves de las tablas en memoria).
  String get etiqueta => switch (this) {
    Nivel.ejecutivo => 'Ejecutivo',
    Nivel.gerente => 'Gerente',
    Nivel.miembro => 'Miembro',
  };

  /// 'ejecutivo' | 'gerente' | 'miembro'.
  String get minuscula => name;

  /// 'E' | 'G' | 'M' (claves de gráficos y reportes).
  String get clave => switch (this) {
    Nivel.ejecutivo => 'E',
    Nivel.gerente => 'G',
    Nivel.miembro => 'M',
  };

  /// 'EJECUTIVOS' | 'GERENTES' | 'MIEMBROS DE EQUIPO' (tabla de puntuación).
  String get plural => switch (this) {
    Nivel.ejecutivo => 'EJECUTIVOS',
    Nivel.gerente => 'GERENTES',
    Nivel.miembro => 'MIEMBROS DE EQUIPO',
  };

  /// Valor de la columna 'NIVEL' en los JSON de benchmark.
  String get nivelJson => switch (this) {
    Nivel.ejecutivo => 'EJECUTIVO',
    Nivel.gerente => 'GERENTE',
    Nivel.miembro => 'MIEMBRO DE EQUIPO',
  };

  /// Regla de las tablas de resultados: contiene 'miembro' -> miembro,
  /// contiene 'gerente' -> gerente, cualquier otro valor -> ejecutivo.
  static Nivel desdeCargoConDefault(String raw) {
    final lower = raw.toLowerCase();
    if (lower.contains('miembro')) return Nivel.miembro;
    if (lower.contains('gerente')) return Nivel.gerente;
    return Nivel.ejecutivo;
  }

  /// Regla del dashboard y los reportes: busca 'ejecutivo', luego 'gerente'
  /// y luego 'miembro'; si no encuentra ninguno devuelve null.
  static Nivel? desdeCargo(String raw) {
    final cargo = raw.toLowerCase().trim();
    if (cargo.contains('ejecutivo')) return Nivel.ejecutivo;
    if (cargo.contains('gerente')) return Nivel.gerente;
    if (cargo.contains('miembro')) return Nivel.miembro;
    return null;
  }

  /// 'E' | 'G' | 'M' -> nivel; null para cualquier otro valor.
  static Nivel? desdeClave(String clave) {
    switch (clave) {
      case 'E':
        return Nivel.ejecutivo;
      case 'G':
        return Nivel.gerente;
      case 'M':
        return Nivel.miembro;
      default:
        return null;
    }
  }

  /// Regla de la pantalla de asociados (cargo guardado en mayúsculas).
  static Nivel? desdeCargoAsociado(String cargo) {
    final up = cargo.toString().toUpperCase();
    if (up == 'EJECUTIVO') return Nivel.ejecutivo;
    if (up == 'GERENTE') return Nivel.gerente;
    if (up == 'MIEMBRO' || up == 'MIEMBRO DE EQUIPO') return Nivel.miembro;
    return null;
  }

  /// Normaliza variantes de cargo a los valores de la columna 'NIVEL' de los
  /// JSON de principios ("M. Equipo", "Miembro de equipo" -> 'MIEMBRO').
  /// Si no reconoce el cargo devuelve el texto limpio en mayúsculas.
  static String normalizarCargoJson(String raw) {
    final s = raw.toUpperCase().replaceAll('.', '').replaceAll(',', '').trim();
    if (s.contains('MIEMBRO')) return 'MIEMBRO';
    if (RegExp(r'^M(\s|$)', caseSensitive: false).hasMatch(s)) return 'MIEMBRO';
    if (s.contains('GERENTE')) return 'GERENTE';
    if (s.contains('EJECUTIVO')) return 'EJECUTIVO';
    return s;
  }

  /// Normaliza a las etiquetas en plural de la tabla de puntuación global.
  static String normalizarCargoPlural(String c) {
    final up = c.toUpperCase().replaceAll(RegExp(r'\s+'), ' ').trim();
    if (up == 'MIEMBRO' || up == 'MIEMBRO DE EQUIPO' || up == 'MIEMBROS') {
      return 'MIEMBROS DE EQUIPO';
    }
    return up;
  }
}
