import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lensys/evaluacion/application/repositorios.dart';
import 'package:lensys/evaluacion/application/tabla_datos.dart';
import 'package:lensys/evaluacion/data/prediagnostico_repository.dart';
import 'package:lensys/evaluacion/domain/models/empresa.dart';
import 'package:lensys/evaluacion/presentation/widgets/prereporte/prereporte_widgets.dart';

/// Calificación en sitio 0-5 → % de la escala Shingo.
const _escalaPct = [0.0, 0.1, 0.3, 0.5, 0.7, 0.9];

const _categoriasSistema = [
  'Seguridad y salud',
  'Trabajo estandarizado del líder',
  'Desarrollo de personas',
  'Reconocimiento',
  'Reclutamiento e incorporación',
  'Sociedad y medio ambiente',
  'Generación e implementación de ideas',
  'Innovación',
  'Automatización inteligente',
  'Solución de problemas',
  'Gestión visual',
  'Evaluación (auditorías)',
  'Comunicación',
  'Medición y reportes',
  'Despliegue de la estrategia',
  'Desarrollo de proveedores',
  'Voz del cliente',
];

const _umbrales = [
  ('Sin reconocimiento', 0.0, Color(0xFFBDBDBD)),
  ('Shingo Bronce', 500.0, Color(0xFFCD7F32)),
  ('Shingo Plata', 650.0, Color(0xFFA8A9AD)),
  ('Shingo Prize', 800.0, doradoPre),
];

// Regla de estimación documental del método (igual que el servidor).
const _reglaBase = {
  'Verde': 0.55,
  'Amarillo': 0.40,
  'Rojo': 0.25,
  'Sin calificar': 0.45,
};
const _ajusteFrecuencia = {
  'Diaria': 0.0,
  'Semanal': 0.0,
  'Mensual': -0.03,
  'Bimestral': -0.03,
  'Trimestral': -0.05,
  'Semestral': -0.05,
  'Anual': -0.08,
  'No declarada': -0.05,
  'Por evento': -0.05,
};
double _estimar(String auto, String freq, String rol) {
  var v = (_reglaBase[auto] ?? 0.45) + (_ajusteFrecuencia[freq] ?? -0.05);
  if (rol == 'miembros' &&
      ['Anual', 'Semestral', 'No declarada', 'Por evento'].contains(freq)) {
    v -= 0.03;
  }
  return v.clamp(0.15, 0.60);
}

String _norm(String s) {
  const de = 'áéíóúüñÁÉÍÓÚÜÑ';
  const a = 'aeiouunAEIOUUN';
  final b = StringBuffer();
  for (final ch in s.split(':').first.trim().split('')) {
    final i = de.indexOf(ch);
    b.write(i >= 0 ? a[i] : ch);
  }
  return b.toString().toLowerCase();
}

const _alias = {
  'reconocer': 'reconocimiento',
  'apoyo': 'soporte',
  'liderazgo de servicio': 'liderazgo de servidor',
  'valentia': 'valorar',
  'analizar': 'analisis',
  'disenar': 'diseno',
  'relacionar': 'relacion',
  'medir': 'medida',
};

String _rolDe(String cargo) {
  final c = cargo.toLowerCase();
  if (c.contains('miembro')) return 'miembros';
  if (c.contains('gerente')) return 'gerentes';
  return 'ejecutivos';
}

/// Muestra mínima a entrevistar por nivel (95% de confianza, margen 10%).
int _muestra(int poblacion) {
  if (poblacion <= 0) return 0;
  const z = 1.96, e = 0.10, p = 0.5;
  final n =
      (poblacion * z * z * p * (1 - p)) /
      (e * e * (poblacion - 1) + z * z * p * (1 - p));
  return math.min(poblacion, n.ceil());
}

double? _prom(Iterable<double> l) =>
    l.isEmpty ? null : l.reduce((a, b) => a + b) / l.length;

// ======================================================================= pantalla

/// Prereporte de la empresa en forma de dashboard (las mismas páginas del
/// Power BI de Lensys), con filtros y gráficas que se pueden tocar. Se
/// completa con las calificaciones del diagnóstico en sitio.
class PrereporteScreen extends ConsumerStatefulWidget {
  const PrereporteScreen({super.key, required this.empresa});

  final Empresa empresa;

  @override
  ConsumerState<PrereporteScreen> createState() => _PrereporteScreenState();
}

class _PrereporteScreenState extends ConsumerState<PrereporteScreen>
    with SingleTickerProviderStateMixin {
  static const _paginas = [
    (Icons.dashboard, 'Resumen'),
    (Icons.calculate_outlined, 'Detalle del puntaje'),
    (Icons.grid_on, 'Principios y comportamientos'),
    (Icons.settings_suggest, 'Sistemas'),
    (Icons.show_chart, 'Resultados'),
    (Icons.favorite_border, 'Cultura y seguridad'),
    (Icons.lightbulb_outline, 'Hallazgos y gaps'),
    (Icons.record_voice_over, 'Guía presencial'),
  ];

  late final TabController _tabs = TabController(
    length: _paginas.length,
    vsync: this,
  );
  EstadoPrediagnostico? _estado;
  List<Map<String, dynamic>> _hallazgosSitio = [];
  String? _error;

  /// Filtros compartidos entre páginas (como los slicers sincronizados).
  final filtros = FiltrosPre();

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    final repo = ref.read(prediagnosticoRepositoryProvider);
    try {
      await ref
          .read(tablaDatosProvider.notifier)
          .sincronizarEmpresa(widget.empresa.id);
    } catch (_) {}
    try {
      final est = await repo.estado(widget.empresa.id);
      List<Map<String, dynamic>> hs = [];
      try {
        hs = await repo.hallazgosDiagnostico(widget.empresa.id);
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _estado = est;
        _hallazgosSitio = hs;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  /// Cambia un filtro y, si se indica, salta a otra página.
  void _filtrar(void Function(FiltrosPre f) cambio, {int? irA}) {
    setState(() => cambio(filtros));
    if (irA != null) _tabs.animateTo(irA);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(tablaDatosProvider.select((s) => s.version));
    final est = _estado;
    final listo = est != null && est.listo;
    return Scaffold(
      backgroundColor: fondoPre,
      appBar: AppBar(
        backgroundColor: azulPre,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Text(
          'Prereporte · ${widget.empresa.nombre}',
          style: const TextStyle(color: Colors.white),
        ),
        actions: [
          if (filtros.activos)
            TextButton.icon(
              onPressed: () => setState(filtros.limpiar),
              icon: const Icon(Icons.filter_alt_off, color: Colors.white),
              label: const Text(
                'Quitar filtros',
                style: TextStyle(color: Colors.white),
              ),
            ),
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            onPressed: _cargar,
          ),
        ],
        bottom:
            listo
                ? TabBar(
                  controller: _tabs,
                  isScrollable: true,
                  labelColor: Colors.white,
                  unselectedLabelColor: Colors.white70,
                  indicatorColor: doradoPre,
                  tabs: [
                    for (final (icono, texto) in _paginas)
                      Tab(icon: Icon(icono, size: 18), text: texto),
                  ],
                )
                : null,
      ),
      body: _cuerpo(),
    );
  }

  Widget _cuerpo() {
    if (_error != null) return Center(child: Text(_error!));
    final est = _estado;
    if (est == null) return const Center(child: CircularProgressIndicator());
    if (!est.listo) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Todavía no hay prereporte. Sube los documentos de la empresa y '
            'pide a la IA que los analice.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    final datos = DatosPre(
      est.resultado!,
      ref.read(tablaDatosProvider).tabla,
      _hallazgosSitio,
    );
    return TabBarView(
      controller: _tabs,
      children: [
        _PaginaResumen(datos: datos, filtrar: _filtrar),
        _PaginaPuntaje(datos: datos),
        _PaginaComportamientos(datos: datos, f: filtros, filtrar: _filtrar),
        _PaginaSistemas(datos: datos, f: filtros, filtrar: _filtrar),
        _PaginaResultados(datos: datos, f: filtros, filtrar: _filtrar),
        _PaginaCultura(datos: datos),
        _PaginaHallazgos(datos: datos, f: filtros, filtrar: _filtrar),
        _PaginaGuia(datos: datos, f: filtros, filtrar: _filtrar),
      ],
    );
  }
}

/// Filtros del dashboard (equivalen a los slicers del Power BI).
class FiltrosPre {
  String? dimension; // 'D1'..'D4'
  String? rol;
  String? autoevaluacion;
  String? principio;
  String? tipoHallazgo;
  String? prioridad;
  String? categoria;
  String? indicador;
  String? lente;

  bool get activos => [
    dimension,
    rol,
    autoevaluacion,
    principio,
    tipoHallazgo,
    prioridad,
    categoria,
    indicador,
    lente,
  ].any((x) => x != null);

  void limpiar() {
    dimension = rol = autoevaluacion = principio = tipoHallazgo = null;
    prioridad = categoria = indicador = lente = null;
  }
}

typedef Filtrar = void Function(void Function(FiltrosPre f) cambio, {int? irA});

// ======================================================================= datos

/// El prereporte de la IA unido a las calificaciones del diagnóstico.
class DatosPre {
  DatosPre(this.pre, this.tabla, this.hallazgosSitio) {
    _calcular();
  }

  final Map<String, dynamic> pre;
  final Map<String, Map<String, List<Map<String, dynamic>>>> tabla;
  final List<Map<String, dynamic>> hallazgosSitio;

  late final List<Map<String, dynamic>> comportamientos = listaPre(
    pre['comportamientos'],
  );
  late final List<Map<String, dynamic>> porDimRol = listaPre(
    pre['por_dimension_y_rol'],
  );
  late final List<Map<String, dynamic>> sistemas = listaPre(pre['sistemas']);
  late final List<Map<String, dynamic>> indicadores = listaPre(
    pre['indicadores'],
  );
  late final List<Map<String, dynamic>> resultados = listaPre(
    pre['resultados'],
  );
  late final List<Map<String, dynamic>> hallazgos = listaPre(pre['hallazgos']);
  late final List<Map<String, dynamic>> gaps = listaPre(pre['gaps']);
  late final List<Map<String, dynamic>> guia = listaPre(pre['guia']);
  late final List<Map<String, dynamic>> checklist = listaPre(pre['checklist']);
  late final List<Map<String, dynamic>> encuesta = listaPre(pre['encuesta']);

  Map<String, dynamic> get prescore =>
      (pre['prescore'] as Map?)?.cast<String, dynamic>() ?? const {};
  double get total => (prescore['total'] as num?)?.toDouble() ?? 0;
  Map<String, double> get porDimension =>
      ((prescore['por_dimension'] as Map?) ?? const {}).map(
        (k, v) => MapEntry('$k', (v as num).toDouble()),
      );

  Map<String, dynamic>? sintesis(String seccion) {
    for (final s in listaPre(pre['sintesis_secciones'])) {
      if (s['seccion'] == seccion) return s;
    }
    if (seccion == 'Resumen') {
      return (pre['sintesis'] as Map?)?.cast<String, dynamic>();
    }
    return null;
  }

  // ---- diagnóstico en sitio
  final proyectadoPorDim = <String, double>{};
  final observadoDimRol = <String, double>{};

  /// Clave `comportamiento normalizado|rol` → % observado.
  final observadoComp = <String, double>{};
  final personasPorRol = <String, int>{};
  int celdasEvaluadas = 0;

  double? documental(Map<String, dynamic> c, String rol) =>
      (((c['por_rol'] as Map?)?[rol] as Map?)?['estimado_documental'] as num?)
          ?.toDouble();
  double? observado(Map<String, dynamic> c, String rol) =>
      observadoComp['${_norm('${c['nombre']}')}|$rol'];

  /// Lo observado si ya se calificó; si no, lo documental.
  double? actual(Map<String, dynamic> c, String rol) =>
      observado(c, rol) ?? documental(c, rol);

  double get totalProyectado =>
      proyectadoPorDim.values.fold(0.0, (a, b) => a + b);

  double? pctDimRol(String dim, String rol) =>
      observadoDimRol['$dim|$rol'] ??
      (porDimRol.firstWhere(
                (f) => 'D${f['dimension_id']}' == dim && f['rol'] == rol,
                orElse: () => const {},
              )['pct_final']
              as num?)
          ?.toDouble();

  double? documentalDimRol(String dim, String rol) =>
      (porDimRol.firstWhere(
                (f) => 'D${f['dimension_id']}' == dim && f['rol'] == rol,
                orElse: () => const {},
              )['pct_final']
              as num?)
          ?.toDouble();

  /// Índice de alineación entre roles de una dimensión: 1 − (máx − mín).
  double? alineacion(String dim) {
    final v = [
      for (final rol in rolesPre)
        if (pctDimRol(dim, rol) != null) pctDimRol(dim, rol)!,
    ];
    if (v.length < 2) return null;
    return 1 - (v.reduce(math.max) - v.reduce(math.min));
  }

  /// Filas de comportamientos declarados por la empresa con su estimado.
  late final List<Map<String, dynamic>> declarados = [
    for (final c in comportamientos)
      for (final d in listaPre(c['declarados_por_la_empresa']))
        {
          ...d,
          'benchmark': c['nombre'],
          'principio': c['principio'],
          'principio_id': c['principio_id'],
          'dimension': 'D${c['dimension_id']}',
          'estimado': _estimar(
            '${d['autoevaluacion']}',
            '${d['frecuencia']}',
            '${d['rol']}',
          ),
        },
  ];

  /// Madurez de un sistema con la fórmula del método.
  double madurezSistema(Map<String, dynamic> s) {
    final nombre = _norm('${s['nombre']}');
    final est = [
      for (final d in declarados)
        if (_norm('${d['sistema']}').isNotEmpty &&
            (_norm('${d['sistema']}').contains(nombre) ||
                nombre.contains(_norm('${d['sistema']}'))))
          d['estimado'] as double,
    ];
    final prom = _prom(est) ?? 0.35;
    bool lleno(Object? v) => '${v ?? ''}'.trim().isNotEmpty;
    final campos = [
      lleno(s['estandares']),
      lleno(s['informes']),
      lleno(s['retroalimentacion']),
      lleno(s['cadencia']),
      lleno(s['kpi']),
      s['kbi_declarados'] == true,
      s['mejora_documentada'] == true,
      s['tiene_tabla_comportamientos'] == true,
    ];
    return 0.7 * prom + 0.3 * (campos.where((x) => x).length / 8) * 0.6;
  }

  void _calcular() {
    final valores = <String, List<int>>{};
    final personas = <String, Set<String>>{};
    for (final porEval in tabla.values) {
      for (final filas in porEval.values) {
        for (final f in filas) {
          final v = f['valor'];
          if (v is! num) continue;
          final n = _norm('${f['comportamiento'] ?? ''}');
          final rol = _rolDe('${f['cargo'] ?? ''}');
          valores
              .putIfAbsent('${_alias[n] ?? n}|$rol', () => [])
              .add(v.toInt());
          personas.putIfAbsent(rol, () => {}).add('${f['asociado_id']}');
        }
      }
    }
    proyectadoPorDim.addAll({'D1': 0, 'D2': 0, 'D3': 0});
    final suma = <String, double>{};
    final n = <String, int>{};
    for (final c in comportamientos) {
      final dim = 'D${c['dimension_id']}';
      final porRol = (c['por_rol'] as Map?) ?? const {};
      final nombre = _norm('${c['nombre']}');
      for (final rol in rolesPre) {
        final r = (porRol[rol] as Map?) ?? const {};
        final max = (r['puntos_maximos'] as num?)?.toDouble() ?? 0;
        final est = (r['estimado_documental'] as num?)?.toDouble() ?? 0.35;
        final vals = valores['$nombre|$rol'];
        if (vals == null || vals.isEmpty) {
          proyectadoPorDim[dim] = (proyectadoPorDim[dim] ?? 0) + max * est;
          continue;
        }
        celdasEvaluadas++;
        final promedio = vals.reduce((a, b) => a + b) / vals.length;
        final pct = _escalaPct[promedio.round().clamp(0, 5)];
        observadoComp['$nombre|$rol'] = pct;
        proyectadoPorDim[dim] = (proyectadoPorDim[dim] ?? 0) + max * pct;
        suma['$dim|$rol'] = (suma['$dim|$rol'] ?? 0) + pct;
        n['$dim|$rol'] = (n['$dim|$rol'] ?? 0) + 1;
      }
    }
    proyectadoPorDim['D4'] = porDimension['D4'] ?? 0;
    for (final k in suma.keys) {
      observadoDimRol[k] = suma[k]! / n[k]!;
    }
    for (final e in personas.entries) {
      personasPorRol[e.key] = e.value.length;
    }
  }
}

Widget _pagina(List<Widget> hijos) =>
    ListView(padding: const EdgeInsets.all(12), children: hijos);

Color? _colorSemaforo(Object? estado) => switch (estado) {
  'Verde' || 'Entregado' || 'Sí' || 'Completa' => const Color(0xFFC8E6C9),
  'Amarillo' || 'Parcial' => const Color(0xFFFFF3C4),
  'Rojo' ||
  'No entregado' ||
  'No' ||
  'Sin evidencia' => const Color(0xFFFFCDD2),
  _ => null,
};

// ======================================================================= 1. Resumen

class _PaginaResumen extends StatelessWidget {
  const _PaginaResumen({required this.datos, required this.filtrar});

  final DatosPre datos;
  final Filtrar filtrar;

  @override
  Widget build(BuildContext context) {
    final d = datos;
    final aliGlobal = _prom([
      for (final dim in ['D1', 'D2', 'D3'])
        if (d.alineacion(dim) != null) d.alineacion(dim)!,
    ]);
    final checklist = d.checklist;
    final entregado = checklist.where((c) => c['estado'] == 'Entregado').length;
    final parcial = checklist.where((c) => c['estado'] == 'Parcial').length;
    final nivel = _umbrales.lastWhere((u) => d.total >= u.$2);
    final paraBronce = math.max(0, 500 - d.total).round();
    const coloresRol = [azulPre, Color(0xFF1F6FB2), Color(0xFF9DC3E6)];
    return _pagina([
      filaKpis([
        Kpi(titulo: 'Pre-score (de 1,000)', valor: d.total.toStringAsFixed(0)),
        Kpi(titulo: '% del máximo', valor: pctPre(d.total / 1000)),
        Kpi(titulo: 'Nivel de referencia', valor: nivel.$1, color: nivel.$3),
        Kpi(titulo: 'Puntos para Bronce', valor: '$paraBronce'),
        Kpi(
          titulo: 'Con diagnóstico (proyectado)',
          valor: d.totalProyectado.toStringAsFixed(0),
          sub: '${d.celdasEvaluadas}/84 evaluados',
          color: doradoPre,
        ),
        Kpi(titulo: 'Alineación entre roles', valor: pctPre(aliGlobal)),
        if (checklist.isNotEmpty) ...[
          Kpi(
            titulo: 'Info. entregada completa',
            valor: pctPre(entregado / checklist.length),
            sub: '$entregado de ${checklist.length} claves',
          ),
          Kpi(
            titulo: 'Info. (parcial = 50%)',
            valor: pctPre((entregado + 0.5 * parcial) / checklist.length),
          ),
        ],
      ]),
      const SizedBox(height: 12),
      Panel(
        titulo: 'Pre-score vs niveles Bronce · Plata · Shingo Prize',
        sub: 'Rangos de referencia editables, no oficiales',
        child: _Termometro(total: d.total, proyectado: d.totalProyectado),
      ),
      Panel(
        titulo: '% obtenido por dimensión',
        sub: 'Toca una dimensión para ver sus principios y comportamientos',
        child: Column(
          children: [
            barrasPre(
              etiquetas: [for (final k in dimsPre) dimTextoPre[k]!],
              series: [
                [
                  for (final k in dimsPre)
                    (d.porDimension[k] ?? 0) / dimMaxPre[k]!,
                ],
                [
                  for (final k in dimsPre)
                    (d.proyectadoPorDim[k] ?? 0) / dimMaxPre[k]!,
                ],
              ],
              colores: const [azulPre, doradoPre],
              onToque:
                  (i) => filtrar(
                    (f) => f.dimension = i < 3 ? dimsPre[i] : null,
                    irA: i < 3 ? 2 : 4,
                  ),
            ),
            leyendaPre(const [
              (azulPre, 'Documental'),
              (doradoPre, 'Con diagnóstico'),
            ]),
          ],
        ),
      ),
      Panel(
        titulo: 'Alineación entre roles: madurez por rol',
        sub: 'Índice = 1 − (máximo − mínimo) entre los tres roles',
        child: Column(
          children: [
            barrasPre(
              etiquetas: [
                for (final k in ['D1', 'D2', 'D3'])
                  '${dimTextoPre[k]}\nalineación ${pctPre(d.alineacion(k))}',
              ],
              series: [
                for (final rol in rolesPre)
                  [
                    for (final k in ['D1', 'D2', 'D3']) d.pctDimRol(k, rol),
                  ],
              ],
              colores: coloresRol,
              onToque: (i) => filtrar((f) => f.dimension = dimsPre[i], irA: 2),
            ),
            leyendaPre(const [
              (azulPre, 'Ejecutivos'),
              (Color(0xFF1F6FB2), 'Gerentes'),
              (Color(0xFF9DC3E6), 'Miembros'),
            ]),
          ],
        ),
      ),
      Panel(
        titulo: 'Resumen por dimensión y rol (escala de comportamiento)',
        sub: 'Documental → observado cuando ya hay calificaciones en sitio',
        child: TablaPre(
          encabezados: const [
            'Dimensión',
            'Ejecutivos',
            'Gerentes',
            'Miembros',
            'Puntos',
          ],
          anchos: const [170, 100, 100, 100, 80],
          filas: [
            for (final k in ['D1', 'D2', 'D3'])
              [
                dimTextoPre[k]!,
                for (final rol in rolesPre)
                  d.observadoDimRol['$k|$rol'] == null
                      ? '${pctPre(d.documentalDimRol(k, rol))} · N${nivelPre(d.documentalDimRol(k, rol) ?? 0)}'
                      : '${pctPre(d.documentalDimRol(k, rol))} → ${pctPre(d.observadoDimRol['$k|$rol'])}',
                '${(d.porDimension[k] ?? 0).toStringAsFixed(0)} / ${dimMaxPre[k]!.toStringAsFixed(0)}',
              ],
          ],
          colores: [
            for (final k in ['D1', 'D2', 'D3'])
              [
                null,
                for (final rol in rolesPre) colorPct(d.pctDimRol(k, rol)),
                null,
              ],
          ],
        ),
      ),
      Panel(
        titulo: 'Resultados por categoría (escala de resultados)',
        sub: 'Toca una categoría para ver sus indicadores',
        child: TablaPre(
          encabezados: const ['Categoría', 'Promedio', 'Nivel', 'Puntos'],
          anchos: const [210, 80, 60, 80],
          filas: [
            for (final r in d.resultados)
              [
                '${r['categoria']}',
                pctPre(r['promedio'] as num?),
                'N${nivelPre((r['promedio'] as num?)?.toDouble() ?? 0)}',
                '${r['puntos']} / 40',
              ],
          ],
          colores: [
            for (final r in d.resultados)
              [null, colorPct((r['promedio'] as num?)?.toDouble()), null, null],
          ],
          onToqueFila:
              (i) => filtrar(
                (f) => f.categoria = '${d.resultados[i]['categoria']}',
                irA: 4,
              ),
        ),
      ),
      Panel(
        titulo: 'Muestra a entrevistar',
        sub: 'Fórmula estadística con 95% de confianza y ±10% de margen',
        child: _Muestra(datos: d),
      ),
      SintesisPre(datos: d.sintesis('Resumen')),
      Panel(
        titulo: 'Documentos analizados',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final doc in listaPre(d.pre['documentos_analizados']))
              Text(
                '• ${doc['nombre']}: ${doc['leido']}',
                style: const TextStyle(fontSize: 12),
              ),
          ],
        ),
      ),
    ]);
  }
}

/// Barra de 0 a 1,000 con los rangos de reconocimiento y las marcas del
/// pre-score documental y del proyectado.
class _Termometro extends StatelessWidget {
  const _Termometro({required this.total, required this.proyectado});

  final double total;
  final double proyectado;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (_, c) {
        final w = c.maxWidth;
        double x(double v) => w * (v / 1000).clamp(0.0, 1.0);
        return SizedBox(
          height: 74,
          child: Stack(
            children: [
              for (var i = 0; i < _umbrales.length; i++)
                Positioned(
                  left: x(_umbrales[i].$2),
                  width:
                      x(i + 1 < _umbrales.length ? _umbrales[i + 1].$2 : 1000) -
                      x(_umbrales[i].$2),
                  top: 22,
                  height: 26,
                  child: Container(
                    color: _umbrales[i].$3,
                    alignment: Alignment.center,
                    child: Text(
                      _umbrales[i].$1,
                      style: const TextStyle(fontSize: 10),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              for (final (v, color) in [
                (total, azulPre),
                (proyectado, doradoPre),
              ])
                Positioned(
                  left: (x(v) - 1).clamp(0.0, math.max(0.0, w - 3)),
                  top: 16,
                  height: 38,
                  width: 3,
                  child: Container(color: color),
                ),
              Positioned(
                left: (x(total) - 40).clamp(0.0, math.max(0.0, w - 110)),
                top: 0,
                child: Text(
                  'Documental ${total.round()}',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: azulPre,
                  ),
                ),
              ),
              Positioned(
                left: (x(proyectado) - 40).clamp(0.0, math.max(0.0, w - 110)),
                top: 56,
                child: Text(
                  'Proyectado ${proyectado.round()}',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: doradoPre,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Muestra extends StatelessWidget {
  const _Muestra({required this.datos});

  final DatosPre datos;

  @override
  Widget build(BuildContext context) {
    final poblacion = <String, int>{};
    for (final p in listaPre(datos.pre['poblacion'])) {
      final rol = '${p['nivel']}';
      poblacion[rol] =
          (poblacion[rol] ?? 0) + ((p['total'] as num?)?.toInt() ?? 0);
    }
    if (poblacion.values.every((v) => v == 0)) {
      return const Text(
        'Los documentos no traen la población por nivel. Sube el organigrama o '
        'la plantilla por nivel para calcular la muestra.',
        style: TextStyle(fontSize: 12),
      );
    }
    int muestra(String rol) => _muestra(poblacion[rol] ?? 0);
    return TablaPre(
      encabezados: const [
        'Nivel',
        'Población',
        'Muestra',
        'Entrevistados',
        'Avance',
      ],
      anchos: const [110, 90, 80, 100, 80],
      filas: [
        for (final rol in rolesPre)
          [
            rolTextoPre[rol]!,
            '${poblacion[rol] ?? 0}',
            '${muestra(rol)}',
            '${datos.personasPorRol[rol] ?? 0}',
            pctPre(
              muestra(rol) == 0
                  ? null
                  : (datos.personasPorRol[rol] ?? 0) / muestra(rol),
            ),
          ],
      ],
    );
  }
}

// ======================================================================= 2. Puntaje

class _PaginaPuntaje extends StatelessWidget {
  const _PaginaPuntaje({required this.datos});

  final DatosPre datos;

  @override
  Widget build(BuildContext context) {
    final d = datos;
    final conteo = <String, int>{
      'Entregado': 0,
      'Parcial': 0,
      'No entregado': 0,
    };
    for (final c in d.checklist) {
      conteo['${c['estado']}'] = (conteo['${c['estado']}'] ?? 0) + 1;
    }
    return _pagina([
      Panel(
        titulo: 'Puntaje por dimensión y rol',
        sub:
            'Promedio documental de los comportamientos + ajuste (motivo) → % '
            'final → puntos ponderados por el peso del rol',
        child: TablaPre(
          encabezados: const [
            'Dimensión',
            'Rol',
            'n',
            'Promedio',
            'Ajuste',
            '% final',
            'Nivel',
            'Puntos',
            'Motivo del ajuste',
          ],
          anchos: const [150, 90, 40, 80, 60, 70, 50, 90, 320],
          filas: [
            for (final f in d.porDimRol)
              [
                '${f['dimension']}',
                rolTextoPre[f['rol']] ?? '${f['rol']}',
                '${f['num_comportamientos'] ?? '-'}',
                pctPre(f['promedio_documental'] as num?),
                '${(((f['ajuste'] as num?) ?? 0) * 100).round()} pp',
                pctPre(f['pct_final'] as num?),
                'N${f['nivel'] ?? '-'}',
                '${f['puntos']} / ${f['puntos_maximos']}',
                '${f['motivo_ajuste'] ?? ''}',
              ],
          ],
          colores: [
            for (final f in d.porDimRol)
              [
                null,
                null,
                null,
                null,
                null,
                colorPct((f['pct_final'] as num?)?.toDouble()),
                null,
                null,
                null,
              ],
          ],
        ),
      ),
      if (d.checklist.isNotEmpty) ...[
        Panel(
          titulo:
              'Información previa (${d.checklist.length} claves de la solicitud)',
          child: donaPre(
            datos: conteo,
            colores: const {
              'Entregado': Color(0xFF3A9D5D),
              'Parcial': doradoPre,
              'No entregado': Color(0xFFC0392B),
            },
          ),
        ),
        Panel(
          titulo: 'Checklist de información',
          sub:
              '% entregado = claves Entregado / total; ponderado = (Entregado + '
              '0.5 × Parcial) / total',
          child: TablaPre(
            encabezados: const ['Clave', 'Estado', 'Evidencia'],
            anchos: const [60, 110, 420],
            filas: [
              for (final c in d.checklist)
                ['${c['clave']}', '${c['estado']}', '${c['evidencia']}'],
            ],
            colores: [
              for (final c in d.checklist)
                [null, _colorSemaforo(c['estado']), null],
            ],
          ),
        ),
      ],
      Panel(
        titulo: 'Método',
        child: Text(
          '${d.pre['metodo'] ?? ''}\n\nEstimado por comportamiento declarado: '
          'semáforo de la empresa (verde 55%, amarillo 40%, rojo 25%, sin '
          'semáforo 45%) + ajuste por frecuencia (mensual −3, trimestral o '
          'semestral −5, anual −8, no declarada −5 puntos; miembros con cadencia '
          'anual o semestral −3 adicional), con tope de 60% sin observación.',
          style: const TextStyle(fontSize: 12),
        ),
      ),
    ]);
  }
}

// ======================================================================= 3. Principios y comportamientos

class _PaginaComportamientos extends StatelessWidget {
  const _PaginaComportamientos({
    required this.datos,
    required this.f,
    required this.filtrar,
  });

  final DatosPre datos;
  final FiltrosPre f;
  final Filtrar filtrar;

  @override
  Widget build(BuildContext context) {
    final d = datos;
    final comps = [
      for (final c in d.comportamientos)
        if ((f.dimension == null || 'D${c['dimension_id']}' == f.dimension) &&
            (f.principio == null || c['principio_id'] == f.principio))
          c,
    ];
    final roles = f.rol == null ? rolesPre : [f.rol!];
    final decl = [
      for (final x in d.declarados)
        if ((f.dimension == null || x['dimension'] == f.dimension) &&
            (f.principio == null || x['principio_id'] == f.principio) &&
            (f.rol == null || x['rol'] == f.rol) &&
            (f.autoevaluacion == null ||
                x['autoevaluacion'] == f.autoevaluacion))
          x,
    ];
    final principios = <String, String>{};
    for (final c in d.comportamientos) {
      if (f.dimension == null || 'D${c['dimension_id']}' == f.dimension) {
        principios['${c['principio_id']}'] = '${c['principio']}';
      }
    }
    double? estPrincipio(String pid) => _prom([
      for (final c in d.comportamientos)
        if (c['principio_id'] == pid)
          for (final rol in roles)
            if (d.actual(c, rol) != null) d.actual(c, rol)!,
    ]);
    final pids = principios.keys.toList();
    final verdes = decl.where((x) => x['autoevaluacion'] == 'Verde').length;
    return _pagina([
      Slicer(
        titulo: 'Dimensión',
        opciones: const ['D1', 'D2', 'D3'],
        valor: f.dimension,
        etiqueta: (k) => dimTextoPre[k]!,
        onCambio:
            (v) => filtrar((x) {
              x.dimension = v;
              x.principio = null;
            }),
      ),
      Slicer(
        titulo: 'Rol',
        opciones: rolesPre,
        valor: f.rol,
        etiqueta: (k) => rolTextoPre[k]!,
        onCambio: (v) => filtrar((x) => x.rol = v),
      ),
      Slicer(
        titulo: 'Autoevaluación de la empresa',
        opciones: const ['Verde', 'Amarillo', 'Rojo', 'Sin calificar'],
        valor: f.autoevaluacion,
        onCambio: (v) => filtrar((x) => x.autoevaluacion = v),
      ),
      if (f.principio != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Align(
            alignment: Alignment.centerLeft,
            child: InputChip(
              label: Text(
                'Principio: ${principios[f.principio] ?? f.principio}',
              ),
              onDeleted: () => filtrar((x) => x.principio = null),
            ),
          ),
        ),
      filaKpis([
        Kpi(titulo: 'Comportamientos declarados', valor: '${decl.length}'),
        Kpi(
          titulo: 'Estimado promedio',
          valor: pctPre(_prom(decl.map((x) => x['estimado'] as double))),
        ),
        Kpi(
          titulo: '% marcados en verde',
          valor: pctPre(decl.isEmpty ? null : verdes / decl.length),
        ),
        Kpi(
          titulo: 'Benchmarks cubiertos',
          valor:
              '${{for (final x in decl) x['benchmark']}.length}/${comps.length}',
        ),
      ]),
      const SizedBox(height: 12),
      Panel(
        titulo: 'Estimado por principio guía',
        sub: 'Toca un principio para filtrar sus comportamientos',
        child: Ranking(
          etiquetas: [for (final p in pids) principios[p]!],
          valores: [for (final p in pids) estPrincipio(p) ?? 0],
          colores: [for (final p in pids) colorPct(estPrincipio(p))],
          seleccionado: f.principio == null ? null : pids.indexOf(f.principio!),
          onToque:
              (i) => filtrar(
                (x) => x.principio = x.principio == pids[i] ? null : pids[i],
              ),
        ),
      ),
      Panel(
        titulo: 'Benchmark × rol',
        sub:
            'Color = madurez. ● = ya calificado en sitio (se muestra lo '
            'observado). Toca una fila para ver el detalle.',
        child: TablaPre(
          encabezados: ['Benchmark', for (final r in roles) rolTextoPre[r]!],
          anchos: [190, for (final _ in roles) 95],
          filas: [
            for (final c in comps)
              [
                '${c['id']}. ${c['nombre']}',
                for (final r in roles)
                  d.observado(c, r) != null
                      ? '${pctPre(d.observado(c, r))} ●'
                      : d.documental(c, r) == null
                      ? 'sin declarar'
                      : pctPre(d.documental(c, r)),
              ],
          ],
          colores: [
            for (final c in comps)
              [null, for (final r in roles) colorPct(d.actual(c, r))],
          ],
          onToqueFila: (i) {
            final c = comps[i];
            detallePre(context, '${c['nombre']} · ${c['principio']}', [
              ('Qué significa', '${c['definicion'] ?? ''}'),
              for (final r in rolesPre)
                (
                  rolTextoPre[r]!,
                  'documental ${pctPre(d.documental(c, r))}'
                      '${d.observado(c, r) == null ? '' : ' · observado ${pctPre(d.observado(c, r))}'}'
                      ' · declarados ${(((c['por_rol'] as Map?)?[r] as Map?)?['comportamientos_declarados']) ?? 0}',
                ),
              for (final x in listaPre(c['declarados_por_la_empresa']))
                (
                  '${rolTextoPre[x['rol']] ?? x['rol']} · ${x['sistema']}',
                  '${x['comportamiento']} (${x['autoevaluacion']}, ${x['frecuencia']})',
                ),
            ]);
          },
        ),
      ),
      Panel(
        titulo: 'Resultados por benchmark con su definición corta',
        child: TablaPre(
          encabezados: const [
            'Principio',
            'Benchmark',
            'Qué significa',
            'Estimado',
            'Declarados',
          ],
          anchos: const [150, 110, 300, 70, 80],
          filas: [
            for (final c in comps)
              [
                '${c['principio']}',
                '${c['nombre']}',
                '${c['definicion'] ?? ''}',
                pctPre(
                  _prom([
                    for (final r in roles)
                      if (d.actual(c, r) != null) d.actual(c, r)!,
                  ]),
                ),
                '${listaPre(c['declarados_por_la_empresa']).where((x) => f.rol == null || x['rol'] == f.rol).length}',
              ],
          ],
        ),
      ),
      Panel(
        titulo: 'Comportamientos declarados por la empresa y su estimado',
        child: TablaPre(
          encabezados: const [
            'Sistema',
            'Benchmark',
            'Rol',
            'Comportamiento declarado',
            'Autoevaluación',
            'Frecuencia',
            'Estimado',
          ],
          anchos: const [130, 100, 80, 320, 100, 90, 70],
          filas: [
            for (final x in decl)
              [
                '${x['sistema']}',
                '${x['benchmark']}',
                rolTextoPre[x['rol']] ?? '${x['rol']}',
                '${x['comportamiento']}',
                '${x['autoevaluacion']}',
                '${x['frecuencia']}',
                pctPre(x['estimado'] as double),
              ],
          ],
          colores: [
            for (final x in decl)
              [
                null,
                null,
                null,
                null,
                _colorSemaforo(x['autoevaluacion']),
                null,
                colorPct(x['estimado'] as double),
              ],
          ],
        ),
      ),
      SintesisPre(datos: d.sintesis('Principios y comportamientos')),
    ]);
  }
}

// ======================================================================= 4. Sistemas

class _PaginaSistemas extends StatelessWidget {
  const _PaginaSistemas({
    required this.datos,
    required this.f,
    required this.filtrar,
  });

  final DatosPre datos;
  final FiltrosPre f;
  final Filtrar filtrar;

  @override
  Widget build(BuildContext context) {
    final d = datos;
    final sis = [
      for (final s in d.sistemas)
        if (f.dimension == null || s['dimension'] == f.dimension) s,
    ]..sort((a, b) => d.madurezSistema(b).compareTo(d.madurezSistema(a)));
    final porCat = <String, List<Map<String, dynamic>>>{};
    for (final s in d.sistemas) {
      porCat.putIfAbsent('${s['categoria']}', () => []).add(s);
    }
    String cobertura(String cat) {
      final l = porCat[cat];
      if (l == null || l.isEmpty) return 'Sin evidencia';
      final completo = l.any(
        (s) =>
            s['kbi_declarados'] == true &&
            s['tiene_tabla_comportamientos'] == true &&
            '${s['kpi'] ?? ''}'.isNotEmpty,
      );
      return completo ? 'Completa' : 'Parcial';
    }

    final conteo = {'Completa': 0, 'Parcial': 0, 'Sin evidencia': 0};
    for (final c in _categoriasSistema) {
      conteo[cobertura(c)] = conteo[cobertura(c)]! + 1;
    }
    return _pagina([
      Slicer(
        titulo: 'Dimensión',
        opciones: const ['D1', 'D2', 'D3'],
        valor: f.dimension,
        etiqueta: (k) => dimTextoPre[k]!,
        onCambio: (v) => filtrar((x) => x.dimension = v),
      ),
      filaKpis([
        Kpi(titulo: 'Sistemas declarados', valor: '${sis.length}'),
        Kpi(
          titulo: 'Madurez promedio',
          valor: pctPre(_prom(sis.map(d.madurezSistema))),
        ),
        const Kpi(titulo: 'Categorías clave Shingo', valor: '17'),
        Kpi(
          titulo: '% categorías cubiertas por completo',
          valor: pctPre(conteo['Completa']! / 17),
        ),
      ]),
      const SizedBox(height: 12),
      Panel(
        titulo: 'Madurez estimada por sistema',
        sub:
            '70% × promedio de sus comportamientos (35% si no tiene) + 30% × '
            'completitud de la ficha (8 campos) × 60%. Toca un sistema.',
        child:
            sis.isEmpty
                ? const Text('Los documentos no describen sistemas.')
                : Ranking(
                  etiquetas: [for (final s in sis) '${s['nombre']}'],
                  valores: [for (final s in sis) d.madurezSistema(s)],
                  colores: [for (final s in sis) colorPct(d.madurezSistema(s))],
                  onToque: (i) {
                    final s = sis[i];
                    detallePre(context, '${s['nombre']}', [
                      ('Categoría', '${s['categoria']} · ${s['dimension']}'),
                      ('Madurez', pctPre(d.madurezSistema(s))),
                      ('Objetivo', '${s['objetivo'] ?? ''}'),
                      ('Estándares', '${s['estandares'] ?? ''}'),
                      ('Informes', '${s['informes'] ?? ''}'),
                      ('Retroalimentación', '${s['retroalimentacion'] ?? ''}'),
                      ('Cadencia', '${s['cadencia'] ?? ''}'),
                      ('KPI', '${s['kpi'] ?? ''}'),
                      ('KBI', s['kbi_declarados'] == true ? 'Sí' : 'No'),
                      (
                        'Mejora documentada',
                        s['mejora_documentada'] == true ? 'Sí' : 'No',
                      ),
                      (
                        'Tabla de comportamientos',
                        s['tiene_tabla_comportamientos'] == true ? 'Sí' : 'No',
                      ),
                      ('Gap principal', '${s['gap'] ?? ''}'),
                    ]);
                  },
                ),
      ),
      Panel(
        titulo: 'Cobertura de las 17 categorías',
        child: donaPre(
          datos: conteo,
          colores: const {
            'Completa': Color(0xFF3A9D5D),
            'Parcial': doradoPre,
            'Sin evidencia': Color(0xFFC0392B),
          },
        ),
      ),
      Panel(
        titulo: 'Categorías clave de sistemas',
        child: TablaPre(
          encabezados: const ['Categoría', 'Cobertura', 'Sistemas'],
          anchos: const [210, 100, 320],
          filas: [
            for (final c in _categoriasSistema)
              [
                c,
                cobertura(c),
                (porCat[c] ?? const []).map((s) => '${s['nombre']}').join(', '),
              ],
          ],
          colores: [
            for (final c in _categoriasSistema)
              [null, _colorSemaforo(cobertura(c)), null],
          ],
        ),
      ),
      Panel(
        titulo: 'Cálculo de madurez y gap principal',
        child: TablaPre(
          encabezados: const [
            'Sistema',
            'KBI',
            'Mejora',
            'Tabla',
            'Madurez',
            'Gap principal',
          ],
          anchos: const [170, 50, 60, 50, 70, 340],
          filas: [
            for (final s in sis)
              [
                '${s['nombre']}',
                s['kbi_declarados'] == true ? 'Sí' : 'No',
                s['mejora_documentada'] == true ? 'Sí' : 'No',
                s['tiene_tabla_comportamientos'] == true ? 'Sí' : 'No',
                pctPre(d.madurezSistema(s)),
                '${s['gap'] ?? ''}',
              ],
          ],
          colores: [
            for (final s in sis)
              [
                null,
                _colorSemaforo(s['kbi_declarados'] == true ? 'Sí' : 'No'),
                _colorSemaforo(s['mejora_documentada'] == true ? 'Sí' : 'No'),
                _colorSemaforo(
                  s['tiene_tabla_comportamientos'] == true ? 'Sí' : 'No',
                ),
                colorPct(d.madurezSistema(s)),
                null,
              ],
          ],
        ),
      ),
      SintesisPre(datos: d.sintesis('Sistemas')),
    ]);
  }
}

// ======================================================================= 5. Resultados

class _PaginaResultados extends StatelessWidget {
  const _PaginaResultados({
    required this.datos,
    required this.f,
    required this.filtrar,
  });

  final DatosPre datos;
  final FiltrosPre f;
  final Filtrar filtrar;

  @override
  Widget build(BuildContext context) {
    final d = datos;
    final categorias = [for (final r in d.resultados) '${r['categoria']}'];
    final res = [
      for (final r in d.resultados)
        if (f.categoria == null || r['categoria'] == f.categoria) r,
    ];
    final inds = [
      for (final i in d.indicadores)
        if (f.categoria == null || i['categoria'] == f.categoria) i,
    ];
    final conSerie = [
      for (final i in inds)
        if (listaPre(i['serie']).isNotEmpty) i,
    ];
    final elegido =
        conSerie.where((i) => i['indicador'] == f.indicador).firstOrNull ??
        conSerie.firstOrNull;
    final serie =
        elegido == null
            ? const <Map<String, dynamic>>[]
            : listaPre(elegido['serie']);
    final puntos = res.fold<double>(
      0,
      (a, r) => a + ((r['puntos'] as num?)?.toDouble() ?? 0),
    );
    return _pagina([
      Slicer(
        titulo: 'Categoría',
        opciones: categorias,
        valor: f.categoria,
        onCambio:
            (v) => filtrar((x) {
              x.categoria = v;
              x.indicador = null;
            }),
      ),
      filaKpis([
        Kpi(
          titulo: f.categoria == null ? 'Puntos (de 200)' : 'Puntos (de 40)',
          valor: puntos.toStringAsFixed(0),
        ),
        for (final (k, t) in [
          ('estabilidad', 'Estabilidad'),
          ('tendencia_nivel', 'Tendencia / nivel'),
          ('alineacion', 'Alineación'),
          ('mejora', 'Mejora'),
        ])
          Kpi(
            titulo: t,
            valor: pctPre(
              _prom([
                for (final r in res)
                  if (r[k] is num) (r[k] as num).toDouble(),
              ]),
            ),
          ),
      ]),
      const SizedBox(height: 12),
      Panel(
        titulo: 'Serie del indicador: valor vs meta',
        sub:
            conSerie.isEmpty
                ? 'Los documentos no traen series de datos para esta categoría.'
                : 'Valores leídos de tablas o gráficas de los documentos (aproximados)',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (elegido != null)
              DropdownButton<String>(
                isExpanded: true,
                value: '${elegido['indicador']}',
                items: [
                  for (final i in conSerie)
                    DropdownMenuItem(
                      value: '${i['indicador']}',
                      child: Text(
                        '${i['indicador']}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (v) => filtrar((x) => x.indicador = v),
              ),
            if (serie.isNotEmpty)
              lineasPre(
                etiquetas: [for (final p in serie) '${p['periodo']}'],
                series: [
                  [for (final p in serie) (p['valor'] as num?)?.toDouble()],
                  [for (final p in serie) (p['meta'] as num?)?.toDouble()],
                ],
                colores: const [Color(0xFF1F6FB2), doradoPre],
                nombres: const ['Valor', 'Meta'],
              ),
            if (elegido != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  '${elegido['unidad'] ?? ''} · sentido: ${elegido['sentido'] ?? ''} · meta: ${elegido['meta'] ?? ''}'
                  '${'${elegido['lectura'] ?? ''}'.isEmpty ? '' : '\n${elegido['lectura']}'}',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
          ],
        ),
      ),
      Panel(
        titulo: 'Escala de resultados por lente',
        sub: 'Toca una categoría para filtrar',
        child: Column(
          children: [
            barrasPre(
              etiquetas: [
                for (final r in d.resultados)
                  '${r['categoria']}'.split(',').first,
              ],
              series: [
                for (final k in [
                  'estabilidad',
                  'tendencia_nivel',
                  'alineacion',
                  'mejora',
                ])
                  [for (final r in d.resultados) (r[k] as num?)?.toDouble()],
              ],
              colores: const [
                azulPre,
                Color(0xFF1F6FB2),
                Color(0xFF5DADE2),
                doradoPre,
              ],
              seleccionado:
                  f.categoria == null ? null : categorias.indexOf(f.categoria!),
              onToque:
                  (i) => filtrar(
                    (x) =>
                        x.categoria =
                            x.categoria == categorias[i] ? null : categorias[i],
                  ),
            ),
            leyendaPre(const [
              (azulPre, 'Estabilidad'),
              (Color(0xFF1F6FB2), 'Tendencia / nivel'),
              (Color(0xFF5DADE2), 'Alineación'),
              (doradoPre, 'Mejora'),
            ]),
          ],
        ),
      ),
      Panel(
        titulo: 'Cobertura de medidas Shingo',
        sub: 'Toca un indicador para ver su serie o su detalle',
        child: TablaPre(
          encabezados: const [
            'Categoría',
            'Indicador',
            'Tipo Shingo',
            '¿Se mide?',
            'Meta',
            'Años',
          ],
          anchos: const [150, 220, 130, 70, 140, 50],
          filas: [
            for (final i in inds)
              [
                '${i['categoria']}',
                '${i['indicador']}',
                '${i['tipo_shingo']}',
                '${i['se_mide']}',
                '${i['meta']}',
                '${i['anios_con_datos']}',
              ],
          ],
          colores: [
            for (final i in inds)
              [
                null,
                null,
                null,
                _colorSemaforo(i['se_mide']),
                null,
                ((i['anios_con_datos'] as num?) ?? 0) >= 3
                    ? const Color(0xFFC8E6C9)
                    : const Color(0xFFFFF3C4),
              ],
          ],
          onToqueFila: (k) {
            final i = inds[k];
            if (listaPre(i['serie']).isNotEmpty) {
              filtrar((x) => x.indicador = '${i['indicador']}');
            } else {
              detallePre(context, '${i['indicador']}', [
                ('Categoría', '${i['categoria']}'),
                ('Tipo Shingo', '${i['tipo_shingo']}'),
                ('¿Se mide?', '${i['se_mide']}'),
                ('Meta', '${i['meta']}'),
                ('Lectura', '${i['lectura'] ?? ''}'),
              ]);
            }
          },
        ),
      ),
      Panel(
        titulo: 'Sustento por categoría',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final r in res)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '${r['categoria']} (${r['puntos']} pts): ',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      TextSpan(text: '${r['comentario'] ?? ''}'),
                    ],
                  ),
                  style: const TextStyle(fontSize: 12),
                ),
              ),
          ],
        ),
      ),
      if ((d.pre['medidas_faltantes'] as List? ?? const []).isNotEmpty)
        Panel(
          titulo: 'Medidas fuertemente recomendadas que faltan',
          child: Text(
            (d.pre['medidas_faltantes'] as List).join(' · '),
            style: const TextStyle(fontSize: 12),
          ),
        ),
      SintesisPre(datos: d.sintesis(f.categoria ?? 'Resultados')),
    ]);
  }
}

// ======================================================================= 6. Cultura

class _PaginaCultura extends StatelessWidget {
  const _PaginaCultura({required this.datos});

  final DatosPre datos;

  @override
  Widget build(BuildContext context) {
    final d = datos;
    final anios =
        {for (final e in d.encuesta) (e['anio'] as num).toInt()}.toList()
          ..sort();
    final preguntas =
        <String>{for (final e in d.encuesta) '${e['pregunta']}'}.toList();
    double? media(String p, int a) {
      for (final e in d.encuesta) {
        if (e['pregunta'] == p && (e['anio'] as num).toInt() == a) {
          return (e['media'] as num?)?.toDouble();
        }
      }
      return null;
    }

    final promedios = [
      for (final a in anios)
        _prom([
          for (final p in preguntas)
            if (media(p, a) != null) media(p, a)!,
        ]),
    ];
    final cultura = '${(d.pre['perfil'] as Map?)?['cultura'] ?? ''}';
    final ultimo = promedios.isEmpty ? null : promedios.last;
    final previo =
        promedios.length < 2 ? null : promedios[promedios.length - 2];
    return _pagina([
      if (anios.isNotEmpty) ...[
        filaKpis([
          Kpi(
            titulo: 'Media ${anios.last} (1–5)',
            valor: ultimo?.toStringAsFixed(2) ?? '-',
          ),
          if (previo != null)
            Kpi(
              titulo: 'Media ${anios[anios.length - 2]} (1–5)',
              valor: previo.toStringAsFixed(2),
            ),
          if (previo != null && ultimo != null)
            Kpi(
              titulo: 'Cambio',
              valor:
                  '${ultimo - previo >= 0 ? '+' : ''}${(ultimo - previo).toStringAsFixed(2)}',
              color:
                  ultimo >= previo
                      ? const Color(0xFF2E7D32)
                      : const Color(0xFFC0392B),
            ),
          Kpi(
            titulo: 'En escala 0–100%',
            valor: pctPre(ultimo == null ? null : (ultimo - 1) / 4),
          ),
        ]),
        const SizedBox(height: 12),
        Panel(
          titulo: 'Tendencia de la encuesta (media de todas las preguntas)',
          child: lineasPre(
            etiquetas: [for (final a in anios) '$a'],
            series: [promedios],
            colores: const [azulPre],
          ),
        ),
        Panel(
          titulo: 'Media por pregunta y año (1–5)',
          child: TablaPre(
            encabezados: ['Pregunta', for (final a in anios) '$a'],
            anchos: [300, for (final _ in anios) 60],
            filas: [
              for (final p in preguntas)
                [
                  p,
                  for (final a in anios) media(p, a)?.toStringAsFixed(2) ?? '-',
                ],
            ],
            colores: [
              for (final p in preguntas)
                [
                  null,
                  for (final a in anios)
                    colorPct(
                      media(p, a) == null
                          ? null
                          : (media(p, a)! - 1) / 4 * 0.75,
                    ),
                ],
            ],
          ),
        ),
      ] else
        const Panel(
          titulo: 'Encuesta de clima o compromiso',
          child: Text(
            'Los documentos no traen resultados de encuestas por pregunta y '
            'año. Súbelos para ver la tendencia.',
            style: TextStyle(fontSize: 12),
          ),
        ),
      if (cultura.trim().isNotEmpty)
        Panel(
          titulo: 'Lo que dicen los documentos sobre la cultura',
          child: Text(cultura, style: const TextStyle(fontSize: 12)),
        ),
      SintesisPre(datos: d.sintesis('Cultura y seguridad')),
    ]);
  }
}

// ======================================================================= 7. Hallazgos y gaps

class _PaginaHallazgos extends StatelessWidget {
  const _PaginaHallazgos({
    required this.datos,
    required this.f,
    required this.filtrar,
  });

  final DatosPre datos;
  final FiltrosPre f;
  final Filtrar filtrar;

  static const _tipos = [
    'Fortaleza',
    'Oportunidad',
    'Inconsistencia',
    'Brecha de información',
  ];
  static const _colorTipo = {
    'Fortaleza': Color(0xFF2E7D32),
    'Oportunidad': Color(0xFFEF6C00),
    'Inconsistencia': Color(0xFF7B1FA2),
    'Brecha de información': Color(0xFF546E7A),
    'fortaleza': Color(0xFF2E7D32),
    'oportunidad': Color(0xFFEF6C00),
    'brecha': Color(0xFFC0392B),
    'inconsistencia': Color(0xFF7B1FA2),
  };
  static const _dimsH = ['D1', 'D2', 'D3', 'D4', 'D1-D3'];

  @override
  Widget build(BuildContext context) {
    final d = datos;
    String dimNombre(Object? x) => dimTextoPre['$x'] ?? 'Transversal';
    final hs = [
      for (final h in d.hallazgos)
        if ((f.dimension == null || h['dimension_id'] == f.dimension) &&
            (f.tipoHallazgo == null || h['tipo'] == f.tipoHallazgo) &&
            (f.prioridad == null || h['prioridad'] == f.prioridad))
          h,
    ];
    final gaps = [
      for (final g in d.gaps)
        if (f.dimension == null || g['dimension_id'] == f.dimension) g,
    ]..sort(
      (a, b) => ((b['severidad'] as num?) ?? 0).compareTo(
        (a['severidad'] as num?) ?? 0,
      ),
    );
    int contar(String dim, String tipo) =>
        d.hallazgos
            .where((h) => h['dimension_id'] == dim && h['tipo'] == tipo)
            .length;
    return _pagina([
      Slicer(
        titulo: 'Dimensión',
        opciones: _dimsH,
        valor: f.dimension,
        etiqueta: dimNombre,
        onCambio: (v) => filtrar((x) => x.dimension = v),
      ),
      Slicer(
        titulo: 'Tipo',
        opciones: _tipos,
        valor: f.tipoHallazgo,
        onCambio: (v) => filtrar((x) => x.tipoHallazgo = v),
      ),
      Slicer(
        titulo: 'Prioridad',
        opciones: const ['Crítica', 'Alta', 'Media', 'Baja'],
        valor: f.prioridad,
        onCambio: (v) => filtrar((x) => x.prioridad = v),
      ),
      filaKpis([
        Kpi(titulo: 'Hallazgos', valor: '${hs.length}'),
        Kpi(titulo: 'Gaps', valor: '${gaps.length}'),
        Kpi(
          titulo: 'Hallazgos en sitio',
          valor: '${d.hallazgosSitio.length}',
          color: doradoPre,
        ),
      ]),
      const SizedBox(height: 12),
      Panel(
        titulo: 'Matriz dimensión × tipo de hallazgo',
        sub: 'Toca una celda para filtrar',
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Table(
            defaultColumnWidth: const FixedColumnWidth(100),
            columnWidths: const {0: FixedColumnWidth(160)},
            border: TableBorder.all(color: grisPre),
            children: [
              TableRow(
                decoration: const BoxDecoration(color: Color(0xFFEEF3F7)),
                children: [
                  const Padding(
                    padding: EdgeInsets.all(6),
                    child: Text('Dimensión', style: TextStyle(fontSize: 11)),
                  ),
                  for (final t in _tipos)
                    Padding(
                      padding: const EdgeInsets.all(6),
                      child: Text(t, style: const TextStyle(fontSize: 11)),
                    ),
                ],
              ),
              for (final dim in _dimsH)
                TableRow(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(6),
                      child: Text(
                        dimNombre(dim),
                        style: const TextStyle(fontSize: 11),
                      ),
                    ),
                    for (final t in _tipos)
                      InkWell(
                        onTap:
                            () => filtrar((x) {
                              x.dimension = dim;
                              x.tipoHallazgo = t;
                            }),
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          alignment: Alignment.center,
                          color:
                              contar(dim, t) == 0
                                  ? null
                                  : _colorTipo[t]!.withAlpha(
                                    (40 + 40 * contar(dim, t)).clamp(40, 200),
                                  ),
                          child: Text(
                            '${contar(dim, t)}',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
      Panel(
        titulo: 'Hallazgos del prereporte',
        sub: 'Toca uno para ver la evidencia',
        child: Column(
          children: [
            for (final h in hs)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  radius: 16,
                  backgroundColor: _colorTipo['${h['tipo']}'] ?? azulPre,
                  child: Text(
                    '${h['id']}',
                    style: const TextStyle(fontSize: 10, color: Colors.white),
                  ),
                ),
                title: Text('${h['titulo']}'),
                subtitle: Text(
                  '${dimNombre(h['dimension_id'])} · ${h['tipo']} · ${h['prioridad']}',
                ),
                onTap:
                    () => detallePre(context, '${h['id']} · ${h['titulo']}', [
                      ('Tipo', '${h['tipo']} · prioridad ${h['prioridad']}'),
                      ('Dimensión', dimNombre(h['dimension_id'])),
                      ('Sistema', '${h['sistema'] ?? ''}'),
                      ('Descripción', '${h['descripcion'] ?? ''}'),
                      ('Evidencia', '${h['evidencia'] ?? ''}'),
                    ]),
              ),
          ],
        ),
      ),
      Panel(
        titulo: 'Principales gaps (severidad 1–5)',
        child: Column(
          children: [
            for (final g in gaps)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  radius: 14,
                  backgroundColor: Color.lerp(
                    const Color(0xFFFFE082),
                    const Color(0xFFC0392B),
                    ((((g['severidad'] as num?) ?? 1) - 1) / 4).toDouble(),
                  ),
                  child: Text(
                    '${g['severidad']}',
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
                title: Text('${g['gap']}'),
                subtitle: Text('Antes de la visita: ${g['accion']}'),
                onTap:
                    () => detallePre(context, '${g['id']} · ${g['gap']}', [
                      ('Dimensión', dimNombre(g['dimension_id'])),
                      ('Severidad', '${g['severidad']}'),
                      ('Acción antes de la visita', '${g['accion'] ?? ''}'),
                      ('Evidencia a pedir', '${g['evidencia'] ?? ''}'),
                    ]),
              ),
          ],
        ),
      ),
      if (d.hallazgosSitio.isNotEmpty)
        Panel(
          titulo: 'Hallazgos del diagnóstico en sitio',
          child: Column(
            children: [
              for (final h in d.hallazgosSitio)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    Icons.circle,
                    size: 12,
                    color: _colorTipo['${h['tipo']}'] ?? azulPre,
                  ),
                  title: Text('${h['titulo']}'),
                  subtitle: Text(
                    '${h['comportamiento']} · ${h['cargo']} — ${h['descripcion']}',
                  ),
                ),
            ],
          ),
        ),
      SintesisPre(datos: d.sintesis('Hallazgos y gaps')),
    ]);
  }
}

// ======================================================================= 8. Guía presencial

class _PaginaGuia extends StatelessWidget {
  const _PaginaGuia({
    required this.datos,
    required this.f,
    required this.filtrar,
  });

  final DatosPre datos;
  final FiltrosPre f;
  final Filtrar filtrar;

  @override
  Widget build(BuildContext context) {
    final d = datos;
    final qs = [
      for (final q in d.guia)
        if ((f.dimension == null || q['dimension_id'] == f.dimension) &&
            (f.rol == null || q['rol'] == f.rol) &&
            (f.lente == null || q['lente'] == f.lente))
          q,
    ];
    return _pagina([
      Slicer(
        titulo: 'Dimensión',
        opciones: dimsPre,
        valor: f.dimension,
        etiqueta: (k) => dimTextoPre[k]!,
        onCambio: (v) => filtrar((x) => x.dimension = v),
      ),
      Slicer(
        titulo: 'Rol',
        opciones: rolesPre,
        valor: f.rol,
        etiqueta: (k) => rolTextoPre[k]!,
        onCambio: (v) => filtrar((x) => x.rol = v),
      ),
      Slicer(
        titulo: 'Lente',
        opciones: const [
          'Frecuencia',
          'Duración',
          'Intensidad',
          'Alcance',
          'Rol',
        ],
        valor: f.lente,
        onCambio: (v) => filtrar((x) => x.lente = v),
      ),
      filaKpis([Kpi(titulo: 'Preguntas', valor: '${qs.length}')]),
      const SizedBox(height: 12),
      Panel(
        titulo: 'Banco de preguntas para el diagnóstico presencial',
        child: TablaPre(
          encabezados: const [
            '#',
            'Rol',
            'Lugar',
            'Pregunta',
            'Qué observar',
            'Lente',
            'Valida',
          ],
          anchos: const [50, 90, 140, 320, 240, 90, 60],
          filas: [
            for (final q in qs)
              [
                '${q['id']}',
                rolTextoPre[q['rol']] ?? '${q['rol']}',
                '${q['lugar']}',
                '${q['pregunta']}',
                '${q['observar']}',
                '${q['lente']}',
                '${q['valida']}',
              ],
          ],
        ),
      ),
      SintesisPre(datos: d.sintesis('Guía presencial')),
    ]);
  }
}
