import 'package:lensys/evaluacion/domain/nivel.dart';
import 'package:lensys/evaluacion/domain/shingo_catalogo.dart';

/// Origen de las preguntas de la evaluación de una empresa.
enum TipoModeloEvaluacion {
  /// Los JSON incluidos en la app (`assets/diagnostico/t1..t3.json`).
  estandar,

  /// Un JSON cargado por el consultor para esa empresa.
  personalizado,
}

/// Modelo de evaluación de una empresa: por cada dimensión, las filas en el
/// mismo formato que `t1..t3.json` (una por principio, comportamiento y
/// nivel). Así principios, calificación y reportes funcionan igual con la
/// evaluación estándar y con una personalizada.
class ModeloEvaluacion {
  const ModeloEvaluacion({
    required this.tipo,
    required this.nombresDimension,
    required this.filasPorDimension,
  });

  final TipoModeloEvaluacion tipo;

  /// Nombre de cada dimensión incluida, por id ('1'..'3'), en orden.
  final Map<String, String> nombresDimension;

  /// Filas tipo `t1..t3.json` por id de dimensión.
  final Map<String, List<Map<String, dynamic>>> filasPorDimension;

  bool get esPersonalizado => tipo == TipoModeloEvaluacion.personalizado;

  /// Ids de las dimensiones incluidas, en orden.
  List<String> get dimensiones => nombresDimension.keys.toList();

  List<Map<String, dynamic>> filas(String dimensionId) =>
      filasPorDimension[ShingoCatalogo.numeroDimension(
        dimensionId,
      ).toString()] ??
      const [];

  /// Todas las filas, en orden de dimensión.
  List<Map<String, dynamic>> get todasLasFilas => [
    for (final id in dimensiones) ...filas(id),
  ];

  static String _comportamiento(Map<String, dynamic> fila) =>
      fila[ColumnasModelo.comportamiento].toString().split(':').first.trim();

  /// Número de comportamientos distintos de una dimensión (para el avance).
  int totalComportamientos(String dimensionId) =>
      filas(dimensionId).map(_comportamiento).toSet().length;

  /// Comportamientos en orden de aparición (eje de las gráficas).
  List<String> get comportamientos =>
      todasLasFilas.map(_comportamiento).toSet().toList();

  /// Principios en orden de aparición (eje de las gráficas).
  List<String> get principios =>
      todasLasFilas
          .map((f) => f[ColumnasModelo.principio].toString().trim())
          .toSet()
          .toList();
}

/// Columnas de las filas del modelo (las de `t1..t3.json`, más evidencia).
class ColumnasModelo {
  ColumnasModelo._();

  static const principio = 'PRINCIPIOS';
  static const comportamiento = 'BENCHMARK DE COMPORTAMIENTOS';
  static const benchmarkNivel = 'BENCHMARK POR NIVEL';
  static const nivel = 'NIVEL';
  static const guia = 'GUÍA DE PREGUNTAS';

  /// Lista de evidencias esperadas (solo en modelos personalizados).
  static const evidencia = 'EVIDENCIA';
}

/// Convierte el JSON de una evaluación personalizada en un [ModeloEvaluacion].
///
/// Estructura esperada:
/// ```json
/// {
///   "escala": { "niveles": [ {"nivel": 1, "rango": "0-20%", "descripcion": "..."} ] },
///   "dimensiones": [
///     { "id": "1", "nombre": "...", "principios": [
///       { "nombre": "...", "comportamientos": [
///         { "nombre": "...", "descripcion": "...", "evaluacion": {
///           "ejecutivos": { "preguntas": [ {"id": "...", "texto": "..."} ],
///                           "evidencia": ["..."] },
///           "gerentes": {...}, "miembros": {...} } } ] } ] } ]
/// }
/// ```
/// Lanza [FormatException] con la ruta del dato que falta o está mal.
class ModeloPersonalizadoParser {
  ModeloPersonalizadoParser._();

  /// Escala por defecto si el JSON no trae `escala`. Un JSON puede definir
  /// además el nivel 0 ("no se observa"); los niveles 1 a 5 son obligatorios.
  static const escalaPorDefecto = {
    1: 'Nivel 1 (0-20%): Infrecuente, iniciado, apático, aislado',
    2: 'Nivel 2 (21-40%): Por evento, experimental, compromiso individual, en silos',
    3: 'Nivel 3 (41-60%): Frecuente, repetible, compromiso local, funcional',
    4: 'Nivel 4 (61-80%): Consistente, estable, compromiso amplio, varios procesos',
    5: 'Nivel 5 (81-100%): Constante, arraigado, compromiso total, toda la empresa',
  };

  /// Claves de nivel aceptadas en `evaluacion`.
  static const _claveNivel = {
    'ejecutivos': Nivel.ejecutivo,
    'ejecutivo': Nivel.ejecutivo,
    'gerentes': Nivel.gerente,
    'gerente': Nivel.gerente,
    'miembros': Nivel.miembro,
    'miembro': Nivel.miembro,
    'miembros de equipo': Nivel.miembro,
  };

  static ModeloEvaluacion parse(Object? json) {
    final raiz = _mapa(json, 'el archivo');
    final escala = _escala(raiz['escala']);
    final dims = _lista(raiz['dimensiones'], 'dimensiones');

    final nombres = <String, String>{};
    final filas = <String, List<Map<String, dynamic>>>{};
    final vistos = <String>{};

    for (var d = 0; d < dims.length; d++) {
      final ruta = 'dimensiones[$d]';
      final dim = _mapa(dims[d], ruta);
      final id = _texto(dim['id'], '$ruta.id');
      if (!const ['1', '2', '3'].contains(id)) {
        throw FormatException(
          '$ruta.id debe ser 1, 2 o 3 (las tres dimensiones del modelo Shingo); '
          'se recibió "$id".',
        );
      }
      if (nombres.containsKey(id)) {
        throw FormatException('La dimensión $id aparece más de una vez.');
      }
      nombres[id] = _texto(dim['nombre'], '$ruta.nombre');

      final filasDim = <Map<String, dynamic>>[];
      final principios = _lista(dim['principios'], '$ruta.principios');
      for (var p = 0; p < principios.length; p++) {
        final rutaP = '$ruta.principios[$p]';
        final principio = _mapa(principios[p], rutaP);
        final nombreP = _texto(principio['nombre'], '$rutaP.nombre');

        final comps = _lista(
          principio['comportamientos'],
          '$rutaP.comportamientos',
        );
        for (var c = 0; c < comps.length; c++) {
          final rutaC = '$rutaP.comportamientos[$c]';
          final comp = _mapa(comps[c], rutaC);
          final nombreC = _texto(comp['nombre'], '$rutaC.nombre');
          if (nombreC.contains(':')) {
            throw FormatException('$rutaC.nombre no puede contener ":".');
          }
          if (!vistos.add(nombreC.toLowerCase())) {
            throw FormatException(
              'El comportamiento "$nombreC" está repetido; cada comportamiento '
              'debe tener un nombre único.',
            );
          }
          final descripcion = comp['descripcion']?.toString().trim() ?? '';
          final evaluacion = _mapa(comp['evaluacion'], '$rutaC.evaluacion');

          final porNivel = <Nivel, Map<String, dynamic>>{};
          for (final e in evaluacion.entries) {
            final nivel = _claveNivel[e.key.toLowerCase().trim()];
            if (nivel == null) {
              throw FormatException(
                '$rutaC.evaluacion: nivel "${e.key}" no reconocido '
                '(usa ejecutivos, gerentes o miembros).',
              );
            }
            porNivel[nivel] = _mapa(e.value, '$rutaC.evaluacion.${e.key}');
          }
          if (porNivel.isEmpty) {
            throw FormatException(
              '$rutaC.evaluacion debe incluir al menos un nivel.',
            );
          }

          for (final n in Nivel.values) {
            final datos = porNivel[n];
            if (datos == null) continue;
            final rutaN = '$rutaC.evaluacion.${n.etiqueta.toLowerCase()}';
            final preguntas = _preguntas(
              datos['preguntas'],
              '$rutaN.preguntas',
            );
            final evidencia = [
              for (final ev in (datos['evidencia'] as List? ?? const []))
                ev.toString().trim(),
            ]..removeWhere((e) => e.isEmpty);

            filasDim.add({
              ColumnasModelo.principio: nombreP,
              ColumnasModelo.comportamiento: '$nombreC: $descripcion',
              ColumnasModelo.benchmarkNivel: descripcion,
              ColumnasModelo.nivel: n.nivelJson,
              ColumnasModelo.guia: preguntas.map((t) => '- $t').join('\n'),
              ColumnasModelo.evidencia: evidencia,
              // C0 ("no se observa") solo si la escala lo define.
              for (final e in escala.entries) 'C${e.key}': e.value,
            });
          }
        }
      }
      filas[id] = filasDim;
    }

    // Orden fijo 1, 2, 3 aunque el JSON venga en otro orden.
    final orden = nombres.keys.toList()..sort();
    return ModeloEvaluacion(
      tipo: TipoModeloEvaluacion.personalizado,
      nombresDimension: {for (final id in orden) id: nombres[id]!},
      filasPorDimension: filas,
    );
  }

  static Map<int, String> _escala(Object? raw) {
    if (raw == null) return escalaPorDefecto;
    final escala = _mapa(raw, 'escala');
    final niveles = _lista(escala['niveles'], 'escala.niveles');
    final r = <int, String>{};
    for (var i = 0; i < niveles.length; i++) {
      final n = _mapa(niveles[i], 'escala.niveles[$i]');
      final nivel = int.tryParse('${n['nivel']}');
      if (nivel == null || nivel < 0 || nivel > 5) {
        throw FormatException('escala.niveles[$i].nivel debe ser de 0 a 5.');
      }
      final rango = n['rango']?.toString().trim();
      final desc = _texto(n['descripcion'], 'escala.niveles[$i].descripcion');
      r[nivel] =
          'Nivel $nivel${rango == null || rango.isEmpty ? '' : ' ($rango)'}: $desc';
    }
    for (var i = 1; i <= 5; i++) {
      if (!r.containsKey(i)) {
        throw const FormatException(
          'escala.niveles debe incluir los niveles 1 a 5.',
        );
      }
    }
    return r;
  }

  static List<String> _preguntas(Object? raw, String ruta) {
    final lista = _lista(raw, ruta);
    return [
      for (var i = 0; i < lista.length; i++)
        lista[i] is Map
            ? _texto((lista[i] as Map)['texto'], '$ruta[$i].texto')
            : _texto(lista[i], '$ruta[$i]'),
    ];
  }

  static Map<String, dynamic> _mapa(Object? v, String ruta) {
    if (v is Map) return v.cast<String, dynamic>();
    throw FormatException('Se esperaba un objeto en $ruta.');
  }

  static List<Object?> _lista(Object? v, String ruta) {
    if (v is List && v.isNotEmpty) return v;
    throw FormatException('Falta la lista "$ruta" o está vacía.');
  }

  static String _texto(Object? v, String ruta) {
    final s = v?.toString().trim() ?? '';
    if (s.isEmpty) throw FormatException('Falta el dato "$ruta".');
    return s;
  }
}

/// Arma el [ModeloEvaluacion] estándar a partir de las filas de
/// `t1..t3.json` (por id de dimensión).
ModeloEvaluacion modeloEstandar(
  Map<String, List<Map<String, dynamic>>> filasPorDimension,
) => ModeloEvaluacion(
  tipo: TipoModeloEvaluacion.estandar,
  nombresDimension: {
    for (final d in ShingoCatalogo.dimensiones)
      if (filasPorDimension.containsKey(d.id)) d.id: d.nombre,
  },
  filasPorDimension: filasPorDimension,
);
