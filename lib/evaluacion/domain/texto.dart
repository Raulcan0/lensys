import 'dart:convert';

/// Utilidades de texto puras (sin Flutter) usadas por la lógica de evaluación.
extension CapitalizeExtension on String {
  String capitalize() {
    if (isEmpty) return this;
    return this[0].toUpperCase() + substring(1).toLowerCase();
  }

  String titleCase() {
    if (isEmpty) return this;
    return split(RegExp(r"\s+"))
        .map(
          (w) =>
              w.isEmpty
                  ? w
                  : (w[0].toUpperCase() + w.substring(1).toLowerCase()),
        )
        .join(' ');
  }
}

/// Recorta y pone en "Title Case" (p. ej. para guardar principio y cargo).
String normalizarTitulo(String raw) {
  final s = raw.toString().trim();
  if (s.isEmpty) return '';
  return s.titleCase();
}

/// Parser tolerante para el campo `sistemas`, que puede venir como List,
/// como JSON string `["A","B"]` o como CSV `A, B`.
List<String> parseSistemas(dynamic raw) {
  if (raw == null) return <String>[];
  if (raw is List) {
    return raw
        .map((s) => s.toString().trim())
        .where((s) => s.isNotEmpty)
        .toList();
  }
  if (raw is String) {
    final str = raw.trim();
    if (str.isEmpty) return <String>[];
    try {
      final decoded = json.decode(str);
      if (decoded is List) {
        return decoded
            .map((s) => s.toString().trim())
            .where((s) => s.isNotEmpty)
            .toList();
      }
    } catch (_) {}
    return str
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
  }
  return [raw.toString().trim()].where((s) => s.isNotEmpty).toList();
}

const Map<String, String> _acentos = {
  'á': 'a',
  'é': 'e',
  'í': 'i',
  'ó': 'o',
  'ú': 'u',
  'ü': 'u',
  'ñ': 'n',
};

/// Normaliza para comparar nombres: minúsculas, sin acentos, sin puntuación
/// y con espacios simples.
String normalizarParaComparar(String s) {
  var t = s.toString().trim().toLowerCase();
  if (t.isEmpty) return '';
  _acentos.forEach((k, v) => t = t.replaceAll(k, v));
  t = t.replaceAll(RegExp(r"[^a-z0-9\s]"), '');
  t = t.replaceAll(RegExp(r"\s+"), ' ').trim();
  return t;
}

/// Normalizador usado para buscar en los JSON de benchmark: conserva ':'
/// y reemplaza la puntuación por espacios (sin recortar al final).
String normalizarBenchmark(String s) {
  var t = s.toLowerCase().trim();
  _acentos.forEach((k, v) => t = t.replaceAll(k, v));
  t = t.replaceAll(RegExp(r'[^a-z0-9\s:]'), ' ');
  t = t.replaceAll(RegExp(r'\s+'), ' ');
  return t;
}

/// Normalizador tolerante de la tabla de resultados en memoria
/// (minúsculas, sin caracteres no alfanuméricos y espacios simples).
String normalizarClaveTabla(String s) =>
    s
        .toString()
        .toLowerCase()
        .replaceAll(RegExp(r"[^a-z0-9\s]", unicode: true), '')
        .replaceAll(RegExp(r"\s+"), ' ')
        .trim();

/// Extrae el número de dimensión ("d1", "1", "dim2" -> "1"/"2"); '' si no hay.
String numeroDeDimension(String s) {
  final m = RegExp(r"(\d+)").firstMatch(s);
  return m?.group(0) ?? '';
}
