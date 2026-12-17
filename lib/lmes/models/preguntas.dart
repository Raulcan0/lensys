import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

class Tema {
  final int id;
  final String seccion;
  final String benchmark;
  final String nombre;
  final List<String> preguntas;

  const Tema({
    required this.id,
    required this.seccion,
    required this.benchmark,
    required this.nombre,
    required this.preguntas,
  });

  factory Tema.fromJson(Map<String, dynamic> json) {
    final rawPreguntas = _asText(json['preguntas guia']);

    return Tema(
      id: _asInt(json['id']),
      seccion: _asText(json['seccion']),
      benchmark: _asText(json['Benchmark']),
      nombre: _asText(json['Tema']),
      preguntas: rawPreguntas
          .split('\n')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList(growable: false),
    );
  }

  static int _asInt(dynamic value) {
    if (value is int) return value;
    return int.tryParse(value.toString()) ?? 0;
  }

  static String _asText(dynamic value) {
    final text = value?.toString();
    if (text == null) return '';
    return text.trim();
  }
}

typedef Pregunta = Tema;

class TemaProvider {
  static const String _defaultAssetPath = 'assets/lmes/lmes.json';
  static const String _legacyAssetPath = 'assets/lmes.json';

  static List<Tema>? _cache;

  static Future<List<Tema>> cargarTemas({
    String assetPath = _defaultAssetPath,
    bool forceReload = false,
  }) async {
    if (!forceReload && _cache != null) {
      return _cache!;
    }

    final raw = await _leerAssetConFallback(assetPath);
    final decoded = jsonDecode(raw);

    if (decoded is! List) {
      throw const FormatException('El JSON de LMES debe ser una lista.');
    }

    final temas =
        decoded
            .whereType<Map<String, dynamic>>()
            .map(Tema.fromJson)
            .where((tema) => tema.nombre.isNotEmpty && tema.seccion.isNotEmpty)
            .toList()
          ..sort((a, b) => a.id.compareTo(b.id));

    _cache = List<Tema>.unmodifiable(temas);
    return _cache!;
  }

  static Future<String> _leerAssetConFallback(String assetPath) async {
    try {
      return await rootBundle.loadString(assetPath);
    } catch (_) {
      return rootBundle.loadString(_legacyAssetPath);
    }
  }

  static Map<String, List<Tema>> agruparPorSeccion(List<Tema> temas) {
    final bySection = <String, List<Tema>>{};
    for (final tema in temas) {
      bySection.putIfAbsent(tema.seccion, () => <Tema>[]).add(tema);
    }
    return bySection;
  }
}
