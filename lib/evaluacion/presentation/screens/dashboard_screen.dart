// ignore_for_file: use_build_context_synchronously, curly_braces_in_flow_control_structures

import 'package:lensys/evaluacion/domain/models/reporte_comportamiento.dart';
import 'package:lensys/evaluacion/domain/nivel.dart';
import 'package:lensys/evaluacion/domain/reporte_builder.dart';
import 'package:lensys/evaluacion/domain/scoring_service.dart';
import 'package:lensys/evaluacion/application/modelo_evaluacion.dart';
import 'package:lensys/evaluacion/application/sistemas.dart';
import 'package:lensys/evaluacion/domain/shingo_catalogo.dart';
import 'package:lensys/evaluacion/reports/reporte_service.dart';
import 'package:lensys/evaluacion/presentation/widgets/dashboard/dashboard_chart_card.dart';
import 'package:lensys/evaluacion/presentation/widgets/dashboard/dashboard_sidebar.dart';
import 'dart:async';
import 'package:lensys/evaluacion/presentation/charts/multiring.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lensys/evaluacion/presentation/screens/chat_screen.dart';
import 'package:lensys/evaluacion/presentation/widgets/drawer_lensys.dart';
import 'package:lensys/evaluacion/domain/models/empresa.dart';
import 'package:lensys/evaluacion/domain/models/dimension.dart';
import 'package:lensys/evaluacion/application/repositorios.dart';
import 'package:lensys/evaluacion/application/tabla_datos.dart';
import 'package:lensys/evaluacion/presentation/charts/scatter_bubble_chart.dart';
import 'package:lensys/evaluacion/presentation/charts/grouped_bar_chart.dart';
import 'package:lensys/evaluacion/presentation/charts/horizontal_bar_systems_chart.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  final String evaluacionId;
  final Empresa empresa;

  const DashboardScreen({
    super.key,
    required this.evaluacionId,
    required this.empresa,
  });

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  // Datos crudos extraídos del cache o Supabase:
  List<Map<String, dynamic>> _dimensionesRaw = [];

  // Modelos procesados para gráficos:
  List<Dimension> _dimensiones = [];

  // Evaluación elegida para la empresa (ejes de las gráficas y textos de
  // los reportes). Null mientras carga o si no se pudo leer.
  ModeloEvaluacion? _modelo;

  List<String> get _comportamientos =>
      _modelo?.comportamientos ?? ShingoCatalogo.comportamientos;
  List<String> get _principios =>
      _modelo?.principios ?? ShingoCatalogo.principios;

  // Flag para saber si aún estamos cargando
  bool _isLoading = true;
  // Debounce timer para evitar recargas muy frecuentes al recibir notificaciones
  Timer? _reloadTimer;

  @override
  void initState() {
    super.initState();
    _loadCachedOrRemoteData();
    // Escuchar cambios globales de tablas (cuando se actualizan calificaciones/sistemas)
    ref.listenManual(
      tablaDatosProvider.select((s) => s.version),
      (_, _) => _onTablasDataChanged(),
    );
    // Otro usuario pudo agregar sistemas: se vuelve a leer el catálogo
    // (después del primer frame, Riverpod no permite hacerlo en el build).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.invalidate(sistemasCatalogoProvider);
    });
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
    try {
      _modelo = await ref.read(
        modeloEvaluacionProvider(widget.empresa.id).future,
      );
    } catch (e) {
      debugPrint('No se pudo leer el modelo de evaluación: $e');
    }
    final cacheService = ref.read(evaluacionCacheProvider);
    final dashboardRepo = ref.read(dashboardRepositoryProvider);
    await cacheService.init();

    final dynamic rawTables = await cacheService.cargarTablas();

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
        _dimensionesRaw = await dashboardRepo.detallesEvaluacion(
          widget.evaluacionId,
        );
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
      debugPrint(
        'Primera dimensión: ${_dimensiones.first.nombre}, promedio: ${_dimensiones.first.promedioGeneral}',
      );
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
        principios: _principios,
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
        labels: _comportamientos,
      );

  /// Promedios por sistema con el catálogo de sistemas asociados (el mismo
  /// del botón "Sistemas asociados"); mientras carga, el del modelo Shingo.
  Map<String, Map<String, double>> _buildHorizontalBarsData(
    List<String>? catalogo,
  ) => ScoringService.datosBarrasSistemas(
    _dimensionesRaw,
    sistemasOrdenados: catalogo ?? ShingoCatalogo.sistemas,
  );

  Future<List<ReporteComportamiento>> _prepararDatosPdf() async {
    final ModeloEvaluacion modelo = await ref.read(
      modeloEvaluacionProvider(widget.empresa.id).future,
    );
    final benchmarkData = modelo.todasLasFilas;
    return ReporteBuilder.construir(
      raw: _dimensionesRaw,
      dimensiones: _dimensiones,
      benchmarkData: benchmarkData,
    );
  }

  /// Genera y sube el reporte; [formato] es 'WORD', 'PDF' o 'EXCEL' y
  /// [etiqueta] el nombre que se muestra ('Word', 'PDF', 'Excel').
  Future<void> _generarReporte(
    String formato,
    String etiqueta,
    List<String> recomendaciones,
  ) async {
    final storage = ref.read(storageRepositoryProvider);
    final datos = await _prepararDatosPdf();
    final nombreEmpresa = widget.empresa.nombre;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Generando reporte $etiqueta...')));
    await ReporteService.generarYSubirReporte(
      formato: formato,
      datos: datos,
      nombreEmpresa: nombreEmpresa,
      recomendaciones: recomendaciones,
      storage: storage,
      onStatus: (msg) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(msg)));
      },
    );
  }

  Future<void> _onReporteSeleccionado(String formato) async {
    // Los reportes se generan sin recomendaciones.
    final recomendaciones = <String>[];
    if (formato == 'word') {
      await _generarReporte('WORD', 'Word', recomendaciones);
    } else if (formato == 'pdf') {
      await _generarReporte('PDF', 'PDF', recomendaciones);
    } else if (formato == 'excel') {
      await _generarReporte('EXCEL', 'Excel', recomendaciones);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    // Preparar datos para el gráfico de sistemas
    final horizontalData = _buildHorizontalBarsData(
      ref.watch(sistemasCatalogoProvider).value,
    );

    return Scaffold(
      key: _scaffoldKey,

      // Drawer izquierdo para chat (80% del ancho)
      drawer: const SizedBox(child: ChatWidgetDrawer()),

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
                  DashboardChartCard(
                    color: const Color.fromARGB(255, 218, 221, 221),
                    title: 'PROGRESO DIMENSION',
                    child: MultiRingChart(
                      puntosObtenidos: _buildMultiringData(),
                      isDetail: false,
                    ),
                  ),

                  DashboardChartCard(
                    color: const Color.fromARGB(255, 225, 226, 226),
                    title: 'EVALUACION-PRINCIPIO-ROL',
                    child: ScatterBubbleChart(
                      key: ValueKey(
                        'scatter_${DateTime.now().millisecondsSinceEpoch}',
                      ),
                      data: _buildScatterData(),
                      principleNames: _principios,
                      isDetail: false,
                    ),
                  ),

                  DashboardChartCard(
                    color: const Color.fromARGB(255, 225, 226, 226),
                    title: 'EVALUACION COMPORTAMIENTO-ROL',
                    child: GroupedBarChart(
                      data: _buildGroupedBarData(),
                      labels: _comportamientos,
                      minY: 0,
                      maxY: 5,
                    ),
                  ),

                  DashboardChartCard(
                    color: const Color.fromARGB(255, 225, 226, 226),
                    title: 'EVALUACION SISTEMAS-ROL',
                    child: HorizontalBarSystemsChart(
                      data: horizontalData,
                      sistemasOrdenados: horizontalData.keys.toList(),
                      minY: 0,
                      maxY: 5, // Adecuado para promedios en escala 0-5
                    ),
                  ),

                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
          DashboardSidebar(
            onAbrirChat: () => _scaffoldKey.currentState?.openDrawer(),
            onGenerarReporte: _onReporteSeleccionado,
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _reloadTimer?.cancel();
    super.dispose();
  }
}
