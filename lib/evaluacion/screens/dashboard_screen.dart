// ignore_for_file: use_build_context_synchronously, curly_braces_in_flow_control_structures

import 'dart:convert';
import 'package:lensys/evaluacion/domain/models/reporte_comportamiento.dart';
import 'package:lensys/evaluacion/domain/nivel.dart';
import 'package:lensys/evaluacion/domain/reporte_builder.dart';
import 'package:lensys/evaluacion/domain/scoring_service.dart';
import 'package:lensys/evaluacion/services/reporte_service.dart' as reporte_service;
import 'dart:async';
import 'package:flutter/services.dart';
import 'package:lensys/evaluacion/charts/multiring.dart';
import 'package:flutter/material.dart';
import 'package:lensys/evaluacion/widgets/chat_screen.dart';
import 'package:lensys/evaluacion/widgets/drawer_lensys.dart';
import 'package:lensys/evaluacion/domain/models/empresa.dart';
import 'package:lensys/evaluacion/domain/models/dimension.dart';
import 'package:lensys/evaluacion/services/evaluacion_cache_service.dart';
import 'package:lensys/evaluacion/screens/tablas_screen.dart';
import 'package:lensys/evaluacion/charts/scatter_bubble_chart.dart';
import 'package:lensys/evaluacion/charts/grouped_bar_chart.dart';
import 'package:lensys/evaluacion/charts/horizontal_bar_systems_chart.dart';
import 'package:lensys/custom/table_names.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class DashboardScreen extends StatefulWidget {
  final String evaluacionId;
  final Empresa empresa;

  const DashboardScreen({
    super.key,
    required this.evaluacionId,
    required this.empresa,
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  // Datos crudos extraídos del cache o Supabase:
  List<Map<String, dynamic>> _dimensionesRaw = [];

  // Modelos procesados para gráficos:
  List<Dimension> _dimensiones = [];

  // Flag para saber si aún estamos cargando
  bool _isLoading = true;
  // Debounce timer para evitar recargas muy frecuentes al recibir notificaciones
  Timer? _reloadTimer;

  @override
  void initState() {
    super.initState();
    _loadCachedOrRemoteData();
    // Escuchar cambios globales de tablas (cuando se actualizan calificaciones/sistemas)
    try {
      TablasDimensionScreen.dataChanged.addListener(_onTablasDataChanged);
    } catch (_) {}
  }

  void _onTablasDataChanged() {
    // Debounce: esperar 300ms para agrupar múltiples cambios seguidos
    _reloadTimer?.cancel();
    _reloadTimer = Timer(const Duration(milliseconds: 300), () async {
      if (!mounted) return;
      debugPrint('🔔 Tablas cambiadas - recargando datos para dashboard');
      await _loadCachedOrRemoteData();
      if (!mounted) return;
      setState(() {});
    });
  }

  Future<void> _loadCachedOrRemoteData() async {
    final cacheService = EvaluacionCacheService();
    await cacheService.init();

    dynamic rawTables = await cacheService.cargarTablas();

    if (rawTables != null) {
      // Si viene un Map<String, Map<String, List<Map<String, dynamic>>>>
      final List<Map<String, dynamic>> flattened = [];
      if (rawTables is Map<String, dynamic>) {
        for (final dimEntry in rawTables.entries) {
          final innerMap = dimEntry.value;
          if (innerMap is Map<String, dynamic>) {
            for (final listEntry in innerMap.entries) {
              final rowsList = listEntry.value;
              if (rowsList is List<dynamic>) {
                for (final row in rowsList) {
                  if (row is Map<String, dynamic>) {
                    flattened.add(row);
                  }
                }
              }
            }
          }
        }
        _dimensionesRaw = flattened;
      }
      // Si rawTables ya era List<Map<String, dynamic>>
      else if (rawTables is List<dynamic>) {
        _dimensionesRaw = rawTables.cast<Map<String, dynamic>>();
      }
    }

    // Si no hay datos en caché, consultamos Supabase
    if (_dimensionesRaw.isEmpty) {
      try {
        final supabase = Supabase.instance.client;
        final data = await supabase
            .from(TableNames.detallesEvaluacion)
            .select()
            .eq('evaluacion_id', widget.evaluacionId);
        _dimensionesRaw =
            List<Map<String, dynamic>>.from(data as List<dynamic>);
      } catch (e) {
        debugPrint('Error cargando datos de Supabase: $e');
        _dimensionesRaw = [];
      }
    }

    if (_dimensionesRaw.isNotEmpty) {
      _procesarDimensionesDesdeRaw(_dimensionesRaw);
    }

    if (!mounted) return;
    setState(() {
      _isLoading = false;
    });
  }

  void _procesarDimensionesDesdeRaw(List<Map<String, dynamic>> raw) {
    _dimensiones = ScoringService.procesarDimensiones(raw);
    debugPrint('Dimensiones procesadas: ${_dimensiones.length}');
    if (_dimensiones.isNotEmpty) {
      debugPrint('Primera dimensión: ${_dimensiones.first.nombre}, promedio: ${_dimensiones.first.promedioGeneral}');
    }
  }

  /// Datos para el gráfico MultiRing (promedio general por dimensión).
  Map<String, double> _buildMultiringData() =>
      ScoringService.datosMultiring(_dimensiones);

  /// Puntos del gráfico principio-rol (promedio por cargo de cada principio).
  List<ScatterData> _buildScatterData() {
    const double dotRadius = 8.0;
    const colores = {
      Nivel.ejecutivo: Colors.orange,
      Nivel.gerente: Colors.green,
      Nivel.miembro: Colors.blue,
    };
    final list = [
      for (final p in ScoringService.puntosPrincipioRol(
        _dimensiones,
        _dimensionesRaw,
        principios: ScatterBubbleChart.principleNames,
      ))
        ScatterData(
          x: p.x,
          y: p.y,
          color: colores[p.nivel]!,
          radius: dotRadius,
          cargo: p.nivel.etiqueta,
        ),
    ];
    debugPrint('🎯 ScatterChart: Total ${list.length} puntos generados');
    return list;
  }

  Map<String, List<double>> _buildGroupedBarData() =>
      ScoringService.datosBarrasAgrupadas(
        _dimensiones,
        labels: GroupedBarChart.labels,
      );

  Map<String, Map<String, double>> _buildHorizontalBarsData() =>
      ScoringService.datosBarrasSistemas(_dimensionesRaw);

  /// Carga los datos de benchmark desde los archivos JSON
  Future<List<Map<String, dynamic>>> _cargarDatosBenchmark() async {
    final List<Map<String, dynamic>> allData = [];
    
    // Cargar los 3 archivos JSON
    for (int i = 1; i <= 3; i++) {
      try {
        final jsonString = await rootBundle.loadString('assets/t$i.json');
        final List<dynamic> data = json.decode(jsonString);
        allData.addAll(data.cast<Map<String, dynamic>>());
      } catch (e) {
        debugPrint('Error cargando t$i.json: $e');
      }
    }
    
    return allData;
  }

  Future<List<ReporteComportamiento>> _prepararDatosPdf() async {
    final benchmarkData = await _cargarDatosBenchmark();
    return ReporteBuilder.construir(
      raw: _dimensionesRaw,
      dimensiones: _dimensiones,
      benchmarkData: benchmarkData,
    );
  }

  /// Callback al presionar "Generar Word"
  Future<void> _onGenerarReporteWord(List<String> recomendaciones) async {
    final datos = await _prepararDatosPdf();
    final nombreEmpresa = widget.empresa.nombre;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Generando reporte Word...')));
  await reporte_service.ReporteService.generarYSubirReporte(
      formato: 'WORD',
      datos: datos,
      nombreEmpresa: nombreEmpresa,
      recomendaciones: recomendaciones,
      onStatus: (msg) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(msg)));
      },
    );
  }

  /// Callback al presionar "Generar PDF"
  Future<void> _onGenerarReportePdf(List<String> recomendaciones) async {
    final datos = await _prepararDatosPdf();
    final nombreEmpresa = widget.empresa.nombre;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Generando reporte PDF...')));
  await reporte_service.ReporteService.generarYSubirReporte(
      formato: 'PDF',
      datos: datos,
      nombreEmpresa: nombreEmpresa,
      recomendaciones: recomendaciones,
      onStatus: (msg) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(msg)));
      },
    );
  }

  /// Callback al presionar "Generar Excel"
  Future<void> _onGenerarReporteExcel(List<String> recomendaciones) async {
    final datos = await _prepararDatosPdf();
    final nombreEmpresa = widget.empresa.nombre;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Generando reporte Excel...')));
  await reporte_service.ReporteService.generarYSubirReporte(
      formato: 'EXCEL',
      datos: datos,
      nombreEmpresa: nombreEmpresa,
      recomendaciones: recomendaciones,
      onStatus: (msg) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(msg)));
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    // Preparar datos para el gráfico de sistemas
    final horizontalData = _buildHorizontalBarsData();

    return Scaffold(
      key: _scaffoldKey,

      // Drawer izquierdo para chat (80% del ancho)
      drawer: SizedBox(child: const ChatWidgetDrawer()),

      // EndDrawer derecho normal (sin envolver en SizedBox)
      endDrawer: const DrawerLensys(),

      appBar: AppBar(
        backgroundColor: const Color(0xFF003056),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () {
            Navigator.of(context).pop();
          },
        ),
        title: Text(
          'Dashboard - ${widget.empresa.nombre}',
          style: const TextStyle(color: Colors.white, fontSize: 20),
        ),
        centerTitle: true,
      ),

      body: Row(
        children: [
          // ► Lado izquierdo: ListView con los 4 gráficos (ocupa todo el espacio restante)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12.0),
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 8.0),
                children: [
                  _buildChartContainer(
                    child: MultiRingChart(
                      puntosObtenidos: _buildMultiringData(),
                      isDetail: false,
                    ),
                    color: const Color.fromARGB(255, 218, 221, 221),
                    title: 'PROGRESO DIMENSION',
                  ),

                  _buildChartContainer(
                    color: const Color.fromARGB(255, 225, 226, 226),
                    child: ScatterBubbleChart(
                      key: ValueKey(
                        'scatter_${DateTime.now().millisecondsSinceEpoch}',
                      ),
                      data: _buildScatterData(),
                      isDetail: false,
                    ),
                    title: 'EVALUACION-PRINCIPIO-ROL',
                  ),

                  _buildChartContainer(
                    color: const Color.fromARGB(255, 225, 226, 226),
                    title: 'EVALUACION COMPORTAMIENTO-ROL',
                    child: GroupedBarChart(
                      data: _buildGroupedBarData(),
                      minY: 0,
                      maxY: 5,
                    ),
                  ),

                  _buildChartContainer(
                    color: const Color.fromARGB(255, 225, 226, 226),
                    title: 'EVALUACION SISTEMAS-ROL',
                    child: HorizontalBarSystemsChart(
                      data: horizontalData,
                      minY: 0,
                      maxY: 5, // Adecuado para promedios en escala 0-5
                    ),
                  ),

                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
          Container(
            width: 56, // ancho normal de sidebar
            color: const Color.fromARGB(255, 3, 51, 90), // mismo color del AppBar
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(height: 18),
                Tooltip(
                  message: 'Ejecutivo',
                  child: Column(
                    children: [
                      Icon(Icons.help_outline, color: Colors.orange, size: 32),
                      const SizedBox(height: 4),
                      Text(
                        'Ejecutivo',
                        style: TextStyle(
                          color: Colors.orange,
                          fontWeight: FontWeight.bold,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                Tooltip(
                  message: 'Gerente',
                  child: Column(
                    children: [
                      Icon(Icons.help_outline, color: Colors.green, size: 32),
                      const SizedBox(height: 4),
                      Text(
                        'Gerente',
                        style: TextStyle(
                          color: Colors.green,
                          fontWeight: FontWeight.bold,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                Tooltip(
                  message: 'Miembro de equipo',
                  child: Column(
                    children: [
                      Icon(Icons.help_outline, color: Colors.blue, size: 32),
                      const SizedBox(height: 4),
                      Text(
                        'Miembro de equipo',
                        style: TextStyle(
                          color: Colors.blue,
                          fontWeight: FontWeight.bold,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 26),
                // Chat interno
                IconButton(
                  icon: const Icon(Icons.chat, color: Colors.white),
                  onPressed: () => _scaffoldKey.currentState?.openDrawer(),
                  tooltip: 'Chat Interno',
                ),
                // Menú de reportes (PDF, Excel)
                PopupMenuButton<String>(
                  icon: const Icon(Icons.file_present, color: Colors.amber),
                  tooltip: 'Generar Reporte',
                  itemBuilder:
                      (context) => [
                        PopupMenuItem(
                          value: 'word',
                          child: Row(
                            children: [
                              const Icon(Icons.description, color: Colors.blue),
                              SizedBox(width: 8),
                              Text('Reporte Word'),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          value: 'pdf',
                          child: Row(
                            children: [
                              const Icon(
                                Icons.picture_as_pdf,
                                color: Colors.red,
                              ),
                              SizedBox(width: 8),
                              Text('Reporte PDF'),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          value: 'excel',
                          child: Row(
                            children: [
                              const Icon(
                                Icons.table_chart,
                                color: Colors.green,
                              ),
                              SizedBox(width: 8),
                              Text('Reporte Excel'),
                            ],
                          ),
                        ),
                      ],
                  onSelected: (formato) async {
                    // Eliminado requerimiento de recomendaciones: generar reporte sin ellas
                    final recomendaciones = <String>[];
                    if (formato == 'word') {
                      await _onGenerarReporteWord(recomendaciones);
                    } else if (formato == 'pdf') {
                      await _onGenerarReportePdf(recomendaciones);
                    } else if (formato == 'excel') {
                      await _onGenerarReporteExcel(recomendaciones);
                    }
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Cada gráfico está dentro de un contenedor redondeado, con encabezado y margen.
  Widget _buildChartContainer({
    required Color color,
    required String title,
    required Widget child,
  }) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 16),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        children: [
          // Encabezado interno (subtítulo) con fondo blanco
          Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
            color: Color(0xFF003056), // mismo color del AppBar
              ),
            ),
          ),

          // Espacio para el gráfico (alto fijo de 420px)
          Padding(
            padding: const EdgeInsets.all(12.0),
            child: SizedBox(height: 440, child: child),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    // Quitar listener de TablasDimensionScreen y cancelar timer de debounce
    try {
      TablasDimensionScreen.dataChanged.removeListener(_onTablasDataChanged);
    } catch (_) {}
    _reloadTimer?.cancel();
    super.dispose();
  }
}