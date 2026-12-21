import 'package:lensys/evaluacion/domain/models/empresa.dart';
import 'package:lensys/evaluacion/screens/dashboard_screen.dart';
import 'package:lensys/evaluacion/screens/detalles_evaluacion.dart';
import 'package:lensys/evaluacion/application/tabla_datos.dart';
import 'package:lensys/evaluacion/domain/nivel.dart';
import 'package:lensys/evaluacion/domain/scoring_service.dart';
import 'package:lensys/evaluacion/domain/shingo_catalogo.dart';
import 'package:lensys/evaluacion/domain/texto.dart';
import 'package:lensys/evaluacion/widgets/drawer_lensys.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/gestures.dart';

final ScrollController _verticalController = ScrollController();
final ScrollController _horizontalController = ScrollController();

class TablasDimensionScreen extends ConsumerStatefulWidget {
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

  @override
  ConsumerState<TablasDimensionScreen> createState() => _TablasDimensionScreenState();
}

class _TablasDimensionScreenState extends ConsumerState<TablasDimensionScreen>
    with TickerProviderStateMixin {
  final Map<String, String> dimensionInterna = {
    for (final d in ShingoCatalogo.dimensiones) d.nombre: d.claveInterna,
  };

  late List<String> dimensiones;

  @override
  void initState() {
    super.initState();
    dimensiones = dimensionInterna.keys.toList();
    ref.read(tablaDatosProvider.notifier).cargarDesdeCache();
    ref.read(evaluacionAutoSyncProvider).iniciarEscucha(widget.empresaId);
  }

  @override
  void dispose() {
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

  @override
  Widget build(BuildContext context) {
    final tablaDatos = ref.watch(tablaDatosProvider).tabla;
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
                await ref
                    .read(tablaDatosProvider.notifier)
                    .sincronizarEmpresa(widget.empresaId);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Datos sincronizados con éxito'),
                      duration: Duration(seconds: 2),
                    ),
                  );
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
                        tablaDatos,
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
      ref.read(tablaDatosProvider).tabla,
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
