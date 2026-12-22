import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

/// Estado del prereporte que arma la IA con los documentos de la empresa.
class EstadoPrediagnostico {
  const EstadoPrediagnostico({
    required this.estado,
    this.progreso,
    this.error,
    this.resultado,
    this.documentos = const [],
  });

  /// pendiente | analizando | listo | error
  final String estado;
  final String? progreso;
  final String? error;
  final Map<String, dynamic>? resultado;
  final List<Map<String, dynamic>> documentos;

  bool get listo => estado == 'listo' && resultado != null;
  bool get analizando => estado == 'analizando';

  static const pendiente = EstadoPrediagnostico(estado: 'pendiente');
}

/// Documentos de la evaluación (bucket privado `documentos_evaluacion`) y
/// prereporte generado por la función `prediagnostico-ia`.
class PrediagnosticoRepository {
  PrediagnosticoRepository([SupabaseClient? client]) : _clientOverride = client;

  final SupabaseClient? _clientOverride;
  SupabaseClient get _client => _clientOverride ?? Supabase.instance.client;

  static const _bucket = 'documentos_evaluacion';
  static String _carpeta(String empresaId) => 'documentos/$empresaId';

  static const extensionesPermitidas = [
    'pdf',
    'docx',
    'pptx',
    'xlsx',
    'png',
    'jpg',
    'jpeg',
    'csv',
    'txt',
  ];

  Future<List<FileObject>> documentos(String empresaId) async {
    final lista = await _client.storage
        .from(_bucket)
        .list(path: _carpeta(empresaId));
    return lista.where((f) => !f.name.startsWith('.')).toList();
  }

  Future<void> subir(String empresaId, String nombre, Uint8List bytes) async {
    // Nombre seguro para Storage (sin acentos ni símbolos raros).
    final limpio = nombre
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '_')
        .replaceAll(RegExp(r'_+'), '_');
    await _client.storage
        .from(_bucket)
        .uploadBinary(
          '${_carpeta(empresaId)}/$limpio',
          bytes,
          fileOptions: const FileOptions(upsert: true),
        );
  }

  Future<void> borrar(String empresaId, String nombre) async {
    await _client.storage.from(_bucket).remove([
      '${_carpeta(empresaId)}/$nombre',
    ]);
  }

  Future<Map<String, dynamic>> _invocar(Map<String, dynamic> body) async {
    try {
      final r = await _client.functions.invoke('prediagnostico-ia', body: body);
      final d = r.data;
      if (d is Map) return d.cast<String, dynamic>();
      throw Exception('Respuesta inesperada del servidor.');
    } on FunctionException catch (e) {
      final d = e.details;
      throw Exception(
        d is Map && d['error'] is String
            ? d['error']
            : 'El análisis no respondió (${e.status}).',
      );
    }
  }

  /// Prepara el análisis por pasos (o retoma el que quedó a medias si
  /// [reiniciar] es false). Devuelve el plan y los pasos ya hechos.
  Future<({List<Map<String, dynamic>> plan, Set<int> hechos})> iniciar(
    String empresaId,
    String empresaNombre, {
    bool reiniciar = false,
  }) async {
    final d = await _invocar({
      'accion': 'iniciar',
      'empresaId': empresaId,
      'empresaNombre': empresaNombre,
      'reiniciar': reiniciar,
    });
    return (
      plan: [
        for (final p in (d['plan'] as List? ?? const []))
          if (p is Map) p.cast<String, dynamic>(),
      ],
      hechos: {
        for (final h in (d['hechos'] as List? ?? const []))
          if (h is num) h.toInt(),
      },
    );
  }

  /// Ejecuta un paso del análisis (una sola llamada corta a la IA).
  Future<bool> paso(String empresaId, String empresaNombre, int k) async {
    final d = await _invocar({
      'accion': 'paso',
      'empresaId': empresaId,
      'empresaNombre': empresaNombre,
      'paso': k,
    });
    return d['listo'] == true;
  }

  Future<EstadoPrediagnostico> estado(String empresaId) async {
    final fila =
        await _client
            .from('prediagnosticos')
            .select('estado, progreso, error, resultado, documentos')
            .eq('empresa_id', empresaId)
            .maybeSingle();
    if (fila == null) return EstadoPrediagnostico.pendiente;
    return EstadoPrediagnostico(
      estado: '${fila['estado'] ?? 'pendiente'}',
      progreso: fila['progreso'] as String?,
      error: fila['error'] as String?,
      resultado: (fila['resultado'] as Map?)?.cast<String, dynamic>(),
      documentos: [
        for (final d in (fila['documentos'] as List? ?? const []))
          if (d is Map) d.cast<String, dynamic>(),
      ],
    );
  }

  /// Hallazgos guardados durante el diagnóstico en sitio.
  Future<List<Map<String, dynamic>>> hallazgosDiagnostico(
    String empresaId,
  ) async {
    final filas = await _client
        .from('hallazgos_evaluacion')
        .select(
          'comportamiento, cargo, tipo, titulo, descripcion, evidencia, created_at',
        )
        .eq('empresa_id', empresaId)
        .order('created_at', ascending: false);
    return [for (final f in filas) Map<String, dynamic>.from(f)];
  }
}
