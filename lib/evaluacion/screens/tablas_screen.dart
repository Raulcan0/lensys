import 'dart:async';
import 'package:lensys/evaluacion/domain/models/empresa.dart';
import 'package:lensys/evaluacion/screens/dashboard_screen.dart';
import 'package:lensys/evaluacion/screens/detalles_evaluacion.dart';
import 'package:lensys/evaluacion/domain/nivel.dart';
import 'package:lensys/evaluacion/domain/scoring_service.dart';
import 'package:lensys/evaluacion/domain/shingo_catalogo.dart';
import 'package:lensys/evaluacion/domain/texto.dart';
import 'package:lensys/evaluacion/services/evaluacion_cache_service.dart';
import 'package:lensys/evaluacion/widgets/drawer_lensys.dart';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final ScrollController _verticalController = ScrollController();
final ScrollController _horizontalController = ScrollController();

/// Servicio singleton para mantener sincronización automática de calificaciones
class EvaluacionAutoSyncService {
  static final EvaluacionAutoSyncService _instancia =
      EvaluacionAutoSyncService._interna();
  factory EvaluacionAutoSyncService() => _instancia;
  EvaluacionAutoSyncService._interna();

  StreamSubscription<dynamic>? _suscripcion;
  String? _empresaId;

  /// Inicia escucha continua a los cambios de calificaciones
  Future<void> iniciarEscucha(String empresaId) async {
    if (_empresaId == empresaId && _suscripcion != null) return;
    _empresaId = empresaId;
    _suscripcion?.cancel();

    final supabase = Supabase.instance.client;
    try {
      // Algunas tablas no tienen columna `updated_at` en la BD; evitar lanzar
      // PostgrestException por ordenar por una columna inexistente.
      _suscripcion = supabase
          .from('calificaciones')
          .stream(primaryKey: ['id'])
          .eq('id_empresa', empresaId)
          .listen((eventos) async {
            debugPrint(
              '🔄 Cambios detectados en calificaciones (${eventos.length})',
            );
            await EvaluacionCacheService().syncEvaluacionPorEmpresa(empresaId);
          });
    } catch (e, st) {
      debugPrint('⚠️ Error iniciando la suscripción realtime: $e');
      debugPrint(st.toString());
      // Fallback: intentar sincronizar una vez en caso de error (no await aquí)
      EvaluacionCacheService().syncEvaluacionPorEmpresa(empresaId).catchError((
        err,
      ) {
        debugPrint('Error en syncEvaluacionPorEmpresa fallback: $err');
      });
    }
  }

  void detenerEscucha() {
    _suscripcion?.cancel();
    _suscripcion = null;
  }

  bool get estaEscuchando => _suscripcion != null;
}

class TablasDimensionScreen extends StatefulWidget {
  static TablaDatos tablaDatos = ShingoCatalogo.tablaVacia();

  static final ValueNotifier<bool> dataChanged = ValueNotifier<bool>(false);

  final Empresa empresa;
  final String evaluacionId;
  final String asociadoId;
  final String empresaId;
  final String dimension;

  const TablasDimensionScreen({
    super.key,
    required this.empresa,
    required this.evaluacionId,
    required this.asociadoId,
    required this.empresaId,
    required this.dimension,
  });

  static Future<void> actualizarDato(
    String evaluacionId, {
    required String dimension,
    required String principio,
    required String comportamiento,
    required String cargo,
    required int valor,
    required List<String> sistemas,
    required String dimensionId,
    required String asociadoId,
    required String observaciones,
  }) async {
    final tablaDim = tablaDatos.putIfAbsent(dimension, () => {});
    final lista = tablaDim.putIfAbsent(evaluacionId, () => []);

    // Normalizar valores entrantes
    final nPrincipio = normalizarClaveTabla(principio);
    final nComportamiento = normalizarClaveTabla(comportamiento);
    final nCargo = normalizarClaveTabla(cargo);
    final nDimensionId = numeroDeDimension(dimensionId);

    // Buscar índice por comparación tolerante (evita duplicados por mayúsculas/variantes)
    final idx = lista.indexWhere((item) {
      try {
        final itemPrincipio = normalizarClaveTabla(
          item['principio']?.toString() ?? '',
        );
        final itemComp = normalizarClaveTabla(
          item['comportamiento']?.toString() ?? '',
        );
        final itemCargoRaw = normalizarClaveTabla(
          item['cargo_raw']?.toString() ?? '',
        );
        final itemDim = numeroDeDimension(
          item['dimension_id']?.toString() ?? '',
        );
        final itemAsociado = item['asociado_id']?.toString() ?? '';

        // Comparar asociado exacto
        if (itemAsociado != asociadoId) return false;

        // Comparar dimensión por número (si existe)
        if (nDimensionId.isNotEmpty && itemDim.isNotEmpty) {
          if (nDimensionId != itemDim) return false;
        }

        // Comparar principio y comportamiento normalizados
        if (itemPrincipio != nPrincipio) return false;
        if (itemComp != nComportamiento) return false;

        // Para cargo, aceptar coincidencia si las palabras clave (miembro/gerente/ejecutivo)
        // coinciden o si la normalización completa coincide.
        bool cargoMatch = false;
        if (itemCargoRaw.contains('miembro') && nCargo.contains('miembro')) {
          cargoMatch = true;
        }
        if (itemCargoRaw.contains('gerente') && nCargo.contains('gerente')) {
          cargoMatch = true;
        }
        if (itemCargoRaw.contains('ejecutivo') &&
            nCargo.contains('ejecutivo')) {
          cargoMatch = true;
        }
        if (itemCargoRaw == nCargo) cargoMatch = true;

        return cargoMatch;
      } catch (_) {
        return false;
      }
    });

    final row = {
      'principio': principio,
      'comportamiento': comportamiento,
      // 'cargo' es la versión legible, 'cargo_raw' preserva el original
      'cargo': cargo,
      'cargo_raw': cargo,
      'valor': valor,
      'sistemas': sistemas,
      'dimension_id': dimensionId,
      'asociado_id': asociadoId,
      'observaciones': observaciones,
      'updatedAt': DateTime.now().toIso8601String(),
    };

    if (idx >= 0) {
      // Actualizar: mantén campos existentes que no queremos perder
      final existing = Map<String, dynamic>.from(lista[idx]);
      // Si no se proporcionan nuevos sistemas, conservar los previos
      if ((sistemas.isEmpty) && existing['sistemas'] != null) {
        row['sistemas'] = parseSistemas(existing['sistemas']);
      }
      // Si no se proporcionan observaciones nuevas, conservar las previas
      if ((observaciones.toString().trim().isEmpty) &&
          existing['observaciones'] is String) {
        row['observaciones'] = existing['observaciones'];
      }
      existing.addAll(row);
      lista[idx] = existing;
    } else {
      // Agregar nuevo
      lista.add(row);
    }

    await EvaluacionCacheService().guardarTablas(tablaDatos);
    dataChanged.value = !dataChanged.value;
  }

  static Future<void> limpiarDatos() async {
    tablaDatos = ShingoCatalogo.tablaVacia();
    await EvaluacionCacheService().guardarTablas(tablaDatos);
    dataChanged.value = !dataChanged.value;
  }

  @override
  State<TablasDimensionScreen> createState() => _TablasDimensionScreenState();
}

class _TablasDimensionScreenState extends State<TablasDimensionScreen>
    with TickerProviderStateMixin {
  final Map<String, String> dimensionInterna = {
    for (final d in ShingoCatalogo.dimensiones) d.nombre: d.claveInterna,
  };

  late List<String> dimensiones;

  @override
  void initState() {
    super.initState();
    dimensiones = dimensionInterna.keys.toList();
    TablasDimensionScreen.dataChanged.addListener(_onDataChanged);
    _cargarDesdeCache();
    EvaluacionAutoSyncService().iniciarEscucha(widget.empresaId);
  }

  @override
  void dispose() {
    // Eliminar listeners seguros
    TablasDimensionScreen.dataChanged.removeListener(_onDataChanged);

    // Cerrar controladores solo si siguen activos
    try {
      if (_verticalController.hasClients) {
        _verticalController.dispose();
      }
    } catch (_) {}

    try {
      if (_horizontalController.hasClients) {
        _horizontalController.dispose();
      }
    } catch (_) {}

    super.dispose();
  }

  void _onDataChanged() {
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {});
    });
  }

  Future<void> _cargarDesdeCache() async {
    final data = await EvaluacionCacheService().cargarTablas();
    if (data.values.any((m) => m.isNotEmpty)) {
      setState(() => TablasDimensionScreen.tablaDatos = data);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: dimensiones.length,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: const Color(0xFF003056),
          title: const Center(
            child: Text(
              'Resultados en tiempo real',
              style: TextStyle(color: Colors.white),
            ),
          ),
          iconTheme: const IconThemeData(color: Colors.white),
          actions: [
            // 🔄 BOTÓN DE SINCRONIZACIÓN
            IconButton(
              icon: const Icon(Icons.sync, color: Colors.white),
              tooltip: 'Sincronizar datos',
              onPressed: () async {
                final cache = EvaluacionCacheService();
                await cache.syncEvaluacionPorEmpresa(widget.empresaId);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Datos sincronizados con éxito'),
                      duration: Duration(seconds: 2),
                    ),
                  );
                  setState(() {}); // refresca la UI
                  TablasDimensionScreen.dataChanged.value =
                      !TablasDimensionScreen.dataChanged.value;
                }
              },
            ),

            IconButton(
              icon: const Icon(Icons.assessment, color: Colors.white),
              tooltip: 'Ver Dashboard',
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder:
                        (_) => DashboardScreen(
                          evaluacionId: widget.evaluacionId,
                          empresa: widget.empresa,
                        ),
                  ),
                );
              },
            ),
            Builder(
              builder:
                  (context) => IconButton(
                    icon: const Icon(Icons.menu),
                    onPressed: () => Scaffold.of(context).openEndDrawer(),
                  ),
            ),
          ],

          bottom: TabBar(
            indicatorColor: Colors.grey.shade300,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.grey.shade300,
            tabs:
                dimensiones
                    .map((d) => Tab(child: Text(d.titleCase())))
                    .toList(),
          ),
        ),
        endDrawer: const DrawerLensys(),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(8.0),
              child: Center(
                child: Builder(
                  builder:
                      (innerContext) => ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF003056),
                          foregroundColor: Colors.white,
                        ),
                        onPressed: () => _irADetalles(innerContext),
                        child: const Text('Ver detalles y avance'),
                      ),
                ),
              ),
            ),
            Expanded(
              child: TabBarView(
                children:
                    dimensiones.map((dimension) {
                      final filas = ScoringService.filasDeDimension(
                        TablasDimensionScreen.tablaDatos,
                        dimensionInterna[dimension]!,
                      );
                      if (filas.isEmpty) {
                        return const Center(
                          child: Text('No hay datos para mostrar'),
                        );
                      }
                      return _buildDataTable(filas);
                    }).toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDataTable(List<Map<String, dynamic>> filas) {
    return ScrollConfiguration(
      behavior: const ScrollBehavior().copyWith(
        scrollbars: true,
        dragDevices: {
          PointerDeviceKind.touch,
          PointerDeviceKind.mouse,
          PointerDeviceKind.stylus,
          PointerDeviceKind.unknown,
        },
      ),
      child: Scrollbar(
        thumbVisibility: true,
        controller: _verticalController,
        child: SingleChildScrollView(
          controller: _verticalController,
          scrollDirection: Axis.vertical,
          child: Scrollbar(
            thumbVisibility: true,
            controller: _horizontalController,
            notificationPredicate: (_) => true,
            child: SingleChildScrollView(
              controller: _horizontalController,
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.all(8),
              child: DataTable(
                columnSpacing: 36,
                headingRowColor: WidgetStateProperty.resolveWith(
                  (_) => const Color(0xFF003056),
                ),
                dataRowColor: WidgetStateProperty.all(Colors.grey.shade200),
                border: TableBorder.all(color: const Color(0xFF003056)),
                columns: const [
                  DataColumn(
                    label: Text(
                      'Principio',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                  DataColumn(
                    label: Text(
                      'Comportamiento',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                  DataColumn(
                    label: Text(
                      'Ejecutivo',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                  DataColumn(
                    label: Text(
                      'Gerente',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                  DataColumn(
                    label: Text(
                      'Miembro',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                  DataColumn(
                    label: Text(
                      'Ejecutivo Sistemas',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                  DataColumn(
                    label: Text(
                      'Gerente Sistemas',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                  DataColumn(
                    label: Text(
                      'Miembro Sistemas',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                  DataColumn(
                    label: Text(
                      'Ejecutivo observaciones',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                  DataColumn(
                    label: Text(
                      'Gerente observaciones',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                  DataColumn(
                    label: Text(
                      'Miembro observaciones',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                ],
                rows: _buildRowsPrincipioPromedio(filas),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _irADetalles(BuildContext context) {
    final currentIndex = DefaultTabController.of(context).index;
    final dimensionActual = dimensiones[currentIndex];

    final promediosPorDimension = ScoringService.promediosDetallePorDimension(
      TablasDimensionScreen.tablaDatos,
      dimensiones,
      dimensionInterna,
    );

    Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (_) => DetallesEvaluacionScreen(
              dimensionesPromedios: promediosPorDimension,
              empresa: widget.empresa,
              evaluacionId: widget.evaluacionId,
              promedios: promediosPorDimension[dimensionActual],
              dimension: dimensionActual,
              initialTabIndex: currentIndex,
            ),
      ),
    );
  }

  List<DataRow> _buildRowsPrincipioPromedio(List<Map<String, dynamic>> filas) {
    final niveles = [for (final n in Nivel.values) n.etiqueta];
    const estilo = TextStyle(color: Color(0xFF003056));
    return [
      for (final fila in ScoringService.resumenPorComportamiento(filas))
        DataRow(
          cells: [
            DataCell(Text(fila.principio, style: estilo)),
            DataCell(Text(fila.comportamiento, style: estilo)),
            ...niveles.map(
              (n) => DataCell(Text(fila.textoPromedio(n), style: estilo)),
            ),
            ...niveles.map(
              (n) => DataCell(Text(fila.textoSistemas(n), style: estilo)),
            ),
            ...niveles.map(
              (n) => DataCell(Text(fila.textoObservaciones(n), style: estilo)),
            ),
          ],
        ),
    ];
  }
}
