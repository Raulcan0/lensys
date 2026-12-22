import 'package:supabase_flutter/supabase_flutter.dart';

/// Mensaje del chat con el asistente de evaluación.
class MensajeAsistente {
  const MensajeAsistente({required this.esUsuario, required this.texto});

  final bool esUsuario;
  final String texto;

  Map<String, String> toJson() => {
    'rol': esUsuario ? 'user' : 'assistant',
    'texto': texto,
  };
}

/// Llama a la función `asistente-evaluacion` de Supabase, que compara las
/// calificaciones capturadas con el prediagnóstico de la empresa y le
/// sugiere al consultor qué evaluar después. La clave de la IA vive solo en
/// el servidor.
class AsistenteRepository {
  AsistenteRepository([SupabaseClient? client])
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  /// Invoca la función y devuelve el JSON; convierte errores en
  /// [AsistenteException] con un mensaje para el usuario.
  Future<Map<String, dynamic>> _invocar(Map<String, dynamic> body) async {
    try {
      final resp = await _client.functions.invoke(
        'asistente-evaluacion',
        body: body,
      );
      final data = resp.data;
      if (data is Map) return data.cast<String, dynamic>();
      throw const AsistenteException('Respuesta inesperada del asistente.');
    } on FunctionException catch (e) {
      final detalle = e.details;
      throw AsistenteException(
        detalle is Map && detalle['error'] is String
            ? detalle['error'] as String
            : 'El asistente no está disponible (${e.status}).',
      );
    }
  }

  /// Guía para el comportamiento y rol que se va a evaluar: contexto del
  /// prediagnóstico, preguntas y evidencia. Se genera una vez por empresa.
  Future<GuiaAsistente> guia({
    required String empresaId,
    required Map<String, dynamic> actual,
  }) async {
    final d = await _invocar({
      'empresaId': empresaId,
      'modo': 'guia',
      'actual': actual,
    });
    if (d['error'] is String) throw AsistenteException(d['error'] as String);
    return GuiaAsistente.fromJson(d);
  }

  /// Analiza las notas del consultor: calificación sugerida y hallazgos.
  Future<SugerenciaCalificacion> calificar({
    required String empresaId,
    required Map<String, dynamic> actual,
    required String notas,
    GuiaAsistente? guia,
  }) async {
    final d = await _invocar({
      'empresaId': empresaId,
      'modo': 'calificar',
      'actual': actual,
      'notas': notas,
      'guia': guia?.json,
    });
    if (d['error'] is String) throw AsistenteException(d['error'] as String);
    return SugerenciaCalificacion.fromJson(d);
  }

  /// Guarda en Supabase los hallazgos que el consultor aceptó.
  Future<void> guardarHallazgos({
    required String empresaId,
    required Map<String, dynamic> actual,
    required List<HallazgoSugerido> hallazgos,
    String? calificacionId,
    String? asociadoId,
  }) async {
    if (hallazgos.isEmpty) return;
    final d = await _invocar({
      'empresaId': empresaId,
      'modo': 'guardar_hallazgos',
      'actual': actual,
      'calificacionId': calificacionId,
      'asociadoId': asociadoId,
      'hallazgos': [for (final h in hallazgos) h.toJson()],
    });
    if (d['error'] is String) throw AsistenteException(d['error'] as String);
  }

  /// Pide el análisis automático tras guardar una calificación: dónde
  /// evaluar después y por qué. El servidor guarda cada análisis para que
  /// el asistente no se repita y todos vean las mismas prioridades.
  Future<AnalisisAsistente> analizar({
    required String empresaId,
    required Map<String, dynamic> calificacionGuardada,
    required List<Map<String, dynamic>> calificaciones,
  }) async {
    try {
      final resp = await _client.functions.invoke(
        'asistente-evaluacion',
        body: {
          'empresaId': empresaId,
          'modo': 'analisis',
          'actual': calificacionGuardada,
          'calificaciones': calificaciones,
          'mensajes': const [],
        },
      );
      final data = resp.data;
      if (data is Map && data['prioridades'] is List) {
        return AnalisisAsistente(
          resumen: '${data['resumen'] ?? ''}',
          prioridades: [
            for (final p in data['prioridades'] as List)
              if (p is Map)
                PrioridadAsistente.fromJson(p.cast<String, dynamic>()),
          ],
          coberturaPorRol: {
            for (final e
                in ((data['cobertura_por_rol'] as Map?) ?? const {}).entries)
              '${e.key}': '${e.value}',
          },
        );
      }
      if (data is Map && data['respuesta'] is String) {
        throw AsistenteException(data['respuesta'] as String);
      }
      throw const AsistenteException('Respuesta inesperada del asistente.');
    } on FunctionException catch (e) {
      final detalle = e.details;
      throw AsistenteException(
        detalle is Map && detalle['error'] is String
            ? detalle['error'] as String
            : 'El asistente no está disponible (${e.status}).',
      );
    }
  }

  /// Envía la conversación y el estado de la evaluación; devuelve la
  /// respuesta del asistente. Lanza [AsistenteException] con un mensaje
  /// para el usuario si algo falla.
  Future<String> consultar({
    required String empresaId,
    required Map<String, dynamic> actual,
    required List<Map<String, dynamic>> calificaciones,
    required List<MensajeAsistente> mensajes,
  }) async {
    try {
      final resp = await _client.functions.invoke(
        'asistente-evaluacion',
        body: {
          'empresaId': empresaId,
          'actual': actual,
          'calificaciones': calificaciones,
          'mensajes': mensajes.map((m) => m.toJson()).toList(),
        },
      );
      final data = resp.data;
      if (data is Map && data['respuesta'] is String) {
        return data['respuesta'] as String;
      }
      throw const AsistenteException('Respuesta inesperada del asistente.');
    } on FunctionException catch (e) {
      final detalle = e.details;
      final msg =
          detalle is Map && detalle['error'] is String
              ? detalle['error'] as String
              : 'El asistente no está disponible (${e.status}).';
      throw AsistenteException(msg);
    }
  }
}

/// Guía del asistente para un comportamiento, rol y puesto.
class GuiaAsistente {
  const GuiaAsistente({
    required this.json,
    required this.contextoPrevio,
    required this.preguntas,
    required this.pide,
    required this.escuchaVerde,
    required this.escuchaRojo,
    required this.despuesSigue,
  });

  factory GuiaAsistente.fromJson(Map<String, dynamic> j) => GuiaAsistente(
    json: j,
    contextoPrevio: '${j['contexto_previo'] ?? ''}',
    preguntas: [
      for (final p in (j['preguntas'] as List? ?? const []))
        if (p is Map)
          (texto: '${p['texto'] ?? ''}', referencia: '${p['referencia'] ?? ''}'),
    ],
    pide: '${j['pide'] ?? ''}',
    escuchaVerde: '${j['escucha_verde'] ?? ''}',
    escuchaRojo: '${j['escucha_rojo'] ?? ''}',
    despuesSigue: '${j['despues_sigue'] ?? ''}',
  );

  final Map<String, dynamic> json;
  final String contextoPrevio;
  final List<({String texto, String referencia})> preguntas;
  final String pide;
  final String escuchaVerde;
  final String escuchaRojo;
  final String despuesSigue;
}

/// Hallazgo propuesto por el asistente a partir de las notas.
class HallazgoSugerido {
  const HallazgoSugerido({
    required this.tipo,
    required this.titulo,
    required this.descripcion,
    required this.evidencia,
  });

  factory HallazgoSugerido.fromJson(Map<String, dynamic> j) => HallazgoSugerido(
    tipo: '${j['tipo'] ?? ''}',
    titulo: '${j['titulo'] ?? ''}',
    descripcion: '${j['descripcion'] ?? ''}',
    evidencia: '${j['evidencia'] ?? ''}',
  );

  /// fortaleza | oportunidad | brecha | inconsistencia
  final String tipo;
  final String titulo;
  final String descripcion;
  final String evidencia;

  Map<String, String> toJson() => {
    'tipo': tipo,
    'titulo': titulo,
    'descripcion': descripcion,
    'evidencia': evidencia,
  };
}

/// Calificación sugerida por el asistente (el consultor decide).
class SugerenciaCalificacion {
  const SugerenciaCalificacion({
    required this.calificacion,
    required this.confianza,
    required this.justificacion,
    required this.lentes,
    required this.faltaInformacion,
    required this.hallazgos,
  });

  factory SugerenciaCalificacion.fromJson(Map<String, dynamic> j) =>
      SugerenciaCalificacion(
        calificacion: (j['calificacion_sugerida'] as num?)?.toInt() ?? 0,
        confianza: '${j['confianza'] ?? ''}',
        justificacion: '${j['justificacion'] ?? ''}',
        lentes: {
          for (final e in ((j['lentes'] as Map?) ?? const {}).entries)
            '${e.key}': '${e.value}',
        },
        faltaInformacion: '${j['falta_informacion'] ?? ''}',
        hallazgos: [
          for (final h in (j['hallazgos'] as List? ?? const []))
            if (h is Map) HallazgoSugerido.fromJson(h.cast<String, dynamic>()),
        ],
      );

  final int calificacion;
  final String confianza;
  final String justificacion;
  final Map<String, String> lentes;
  final String faltaInformacion;
  final List<HallazgoSugerido> hallazgos;
}

/// Una prioridad del análisis automático.
class PrioridadAsistente {
  const PrioridadAsistente({
    required this.comportamiento,
    required this.rol,
    required this.motivo,
    required this.donde,
    required this.razon,
    required this.queHacer,
    required this.referencia,
  });

  factory PrioridadAsistente.fromJson(Map<String, dynamic> j) =>
      PrioridadAsistente(
        comportamiento: '${j['comportamiento'] ?? ''}',
        rol: '${j['rol'] ?? ''}',
        motivo: '${j['motivo'] ?? ''}',
        donde: '${j['donde'] ?? ''}',
        razon: '${j['razon'] ?? ''}',
        queHacer: '${j['que_preguntar_u_observar'] ?? ''}',
        referencia: '${j['referencia'] ?? ''}',
      );

  final String comportamiento;
  final String rol;

  /// sin_evidencia | falta_informacion | contradiccion | cobertura
  final String motivo;
  final String donde;
  final String razon;
  final String queHacer;
  final String referencia;
}

/// Resultado del análisis que el asistente hace al guardar una calificación.
class AnalisisAsistente {
  const AnalisisAsistente({
    required this.resumen,
    required this.prioridades,
    required this.coberturaPorRol,
  });

  final String resumen;
  final List<PrioridadAsistente> prioridades;

  /// 'ejecutivos' -> '12/28', etc.
  final Map<String, String> coberturaPorRol;
}

class AsistenteException implements Exception {
  const AsistenteException(this.mensaje);

  final String mensaje;

  @override
  String toString() => mensaje;
}
