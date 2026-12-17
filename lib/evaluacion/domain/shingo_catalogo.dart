import 'package:lensys/evaluacion/domain/nivel.dart';

/// Tabla de calificaciones en memoria/cache:
/// 'Dimensión N' -> id (evaluación/asociado) -> filas.
typedef TablaDatos = Map<String, Map<String, List<Map<String, dynamic>>>>;

/// Una de las tres dimensiones del modelo Shingo.
class DimensionShingo {
  /// '1' | '2' | '3' (valor de `id_dimension` en `calificaciones`).
  final String id;

  /// Nombre visible ('IMPULSORES CULTURALES', ...).
  final String nombre;

  /// Clave de la tabla en memoria/cache ('Dimensión 1', ...).
  final String claveInterna;

  /// Identificador en minúsculas ('impulsores_culturales', ...).
  final String claveRuta;

  /// Número de comportamientos de la dimensión (para el % de avance).
  final int totalComportamientos;

  /// Puntos posibles por nivel en el score global.
  final Map<Nivel, double> puntosPorNivel;

  /// Puntos máximos de la dimensión.
  final double puntosMaximos;

  const DimensionShingo({
    required this.id,
    required this.nombre,
    required this.claveInterna,
    required this.claveRuta,
    required this.totalComportamientos,
    required this.puntosPorNivel,
    required this.puntosMaximos,
  });
}

/// Catálogo único del modelo Shingo: dimensiones, principios, comportamientos,
/// sistemas y categorías de resultados. Los principios y comportamientos de
/// cada dimensión (con sus benchmarks por nivel) viven en los JSON
/// `assets/diagnostico/t1..t3.json`.
class ShingoCatalogo {
  ShingoCatalogo._();

  static const List<DimensionShingo> dimensiones = [
    DimensionShingo(
      id: '1',
      nombre: 'IMPULSORES CULTURALES',
      claveInterna: 'Dimensión 1',
      claveRuta: 'impulsores_culturales',
      totalComportamientos: 6,
      puntosPorNivel: {
        Nivel.ejecutivo: 125.0,
        Nivel.gerente: 75.0,
        Nivel.miembro: 50.0,
      },
      puntosMaximos: 250.0,
    ),
    DimensionShingo(
      id: '2',
      nombre: 'MEJORA CONTINUA',
      claveInterna: 'Dimensión 2',
      claveRuta: 'mejora_continua',
      totalComportamientos: 14,
      puntosPorNivel: {
        Nivel.ejecutivo: 70.0,
        Nivel.gerente: 105.0,
        Nivel.miembro: 175.0,
      },
      puntosMaximos: 350.0,
    ),
    DimensionShingo(
      id: '3',
      nombre: 'ALINEAMIENTO EMPRESARIAL',
      claveInterna: 'Dimensión 3',
      claveRuta: 'alineamiento_empresarial',
      totalComportamientos: 8,
      puntosPorNivel: {
        Nivel.ejecutivo: 110.0,
        Nivel.gerente: 60.0,
        Nivel.miembro: 30.0,
      },
      puntosMaximos: 200.0,
    ),
  ];

  /// Dimensión por id ('1'..'3'); null si no existe.
  static DimensionShingo? porId(String id) {
    for (final d in dimensiones) {
      if (d.id == id) return d;
    }
    return null;
  }

  /// Nombre visible por id; 'DIMENSIÓN DESCONOCIDA' si no existe.
  static String nombrePorId(String id) =>
      porId(id)?.nombre ?? 'DIMENSIÓN DESCONOCIDA';

  /// Clave en minúsculas por id; 'desconocida' si no existe.
  static String claveRutaPorId(String id) =>
      porId(id)?.claveRuta ?? 'desconocida';

  /// Número de dimensión (1..3) a partir de "d2", "D3", "2"...; fallback 1.
  static int numeroDimension(String raw) {
    final m = RegExp(r'\d+').firstMatch(raw);
    final n = int.tryParse(m?.group(0) ?? '') ?? 1;
    if (n < 1 || n > 3) return 1;
    return n;
  }

  /// Clave 'Dimensión N' a partir de "d2", "2"...; fallback 'Dimensión 1'.
  static String claveInternaDesde(String raw) =>
      dimensiones[numeroDimension(raw) - 1].claveInterna;

  /// Clave 'Dimensión N' para el `id_dimension` de una fila ('2', '3' o
  /// cualquier otro valor -> 'Dimensión 1').
  static String claveInternaDeIdDimension(String dimensionId) =>
      switch (dimensionId) {
        '2' => 'Dimensión 2',
        '3' => 'Dimensión 3',
        _ => 'Dimensión 1',
      };

  /// Total de comportamientos por id de dimensión; 1 si no existe.
  static int totalComportamientos(String dimensionId) =>
      porId(dimensionId)?.totalComportamientos ?? 1;

  /// Tabla vacía con las tres dimensiones.
  static TablaDatos tablaVacia() => {
    'Dimensión 1': {},
    'Dimensión 2': {},
    'Dimensión 3': {},
  };

  /// Los 10 principios del modelo, en el orden del eje Y del gráfico.
  static const List<String> principios = [
    'Respetar A Cada Individuo',
    'Liderar Con Humildad',
    'Buscar La Perfección',
    'Abrazar El Pensamiento Científico',
    'Enfocarse En El Proceso',
    'Asegurar la Calidad en la Fuente',
    'Mejorar el Flujo y Jalón de Valor',
    'Pensar Sistémicamente',
    'Crear Constancia de Propósito',
    'Crear Valor para el Cliente',
  ];

  /// Los 28 comportamientos, en el orden del gráfico de barras agrupadas.
  static const List<String> comportamientos = [
    'Soporte',
    'Reconocer',
    'Comunidad',
    'Liderazgo de Servidor',
    'Valorar',
    'Empoderar',
    'Mentalidad',
    'Estructura',
    'Reflexionar',
    'Análisis',
    'Colaborar',
    'Comprender',
    'Diseño',
    'Atribución',
    'A Prueba de Errores',
    'Propiedad',
    'Conectar',
    'Ininterrumpido',
    'Demanda',
    'Eliminar',
    'Optimizar',
    'Impacto',
    'Alinear',
    'Aclarar',
    'Comunicar',
    'Relación',
    'Valor',
    'Medida',
  ];

  /// Sistemas en el orden del gráfico de barras horizontales.
  static const List<String> sistemas = [
    'Ambiental',
    'Compromiso',
    'Comunicación',
    'Despliegue de Estrategia',
    'Desarrollo de Personal',
    'EHS',
    'Gestión Visual',
    'Ideas de Mejora',
    'Involucramiento',
    'Medición',
    'Planificación y Programación',
    'Recompensas',
    'Reconocimiento',
    'Seguridad',
    'Sistemas de Mejora',
    'Solución de Problemas',
    'Voz del Cliente',
    'Visitas al Gemba',
  ];

  /// Sistemas sugeridos por comportamiento.
  static const Map<String, String> sistemasRecomendadosPorComportamiento = {
    "Soporte": "Desarrollo de Personal, Medición, Reconocimiento",
    "Reconocer":
        "Medición, Involucramiento, Reconocimiento, Desarrollo de Personal",
    "Comunidad":
        "Seguridad, Ambiental, EHS, Compromiso, Desarrollo de Personal",
    "Liderazgo de Servidor": "Desarrollo de Personal",
    "Valorar": "Desarrollo de Personal, Involucramiento",
    "Empoderar": "Medición, Reconocimiento, Desarrollo de Personal",
    "Mentalidad": "Sistemas de Mejora",
    "Estructura": "Sistemas de Mejora",
    "Reflexionar": "Solución de Problemas",
    "Análisis": "Solución de Problemas",
    "Colaborar": "Solución de Problemas",
    "Comprender": "Solución de Problemas, Gestión Visual",
    "Diseño": "Sistemas de Mejora, Gestión Visual",
    "Atribución": "Sistemas de Mejora, Solución de Problemas",
    "A Prueba de Errores": "Sistemas de Mejora, Solución de Problemas",
    "Propiedad": "Sistemas de Mejora, Solución de Problemas",
    "Conectar": "Sistemas de Mejora",
    "Ininterrumpido": "Planificación y Programación, Sistemas de Mejora",
    "Demanda": "Planificación y Programación",
    "Eliminar": "Voz de cliente, Sistemas de Mejora",
    "Optimizar": "Sistemas de Mejora, Despliegue de Estrategia",
    "Impacto": "Sistemas de Mejora",
    "Alinear": "Despliegue de Estrategia",
    "Aclarar": "Comunicación, Despliegue de Estrategia",
    "Comunicar": "Comunicación, Despliegue de Estrategia",
    "Relación": "Voz del Cliente",
    "Valor": "Voz del Cliente",
    "Medida":
        "Despliegue de Estrategia, Medición, Voz del Cliente, Recompensas, Reconocimientos",
  };

  /// Categorías por defecto de la evaluación de resultados (hojas Shingo).
  static const List<String> categoriasResultados = [
    'seguridad/medio/ambiente/moral',
    'satisfacción del cliente',
    'calidad',
    'costo/productividad',
    'entregas',
  ];

  /// Puntos máximos de la evaluación de resultados (hojas Shingo).
  static const double puntosMaximosResultados = 200;
}
