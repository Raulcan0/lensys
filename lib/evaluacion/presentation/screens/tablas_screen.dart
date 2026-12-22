import 'package:lensys/evaluacion/domain/models/empresa.dart';
import 'package:lensys/evaluacion/presentation/screens/dashboard_screen.dart';
import 'package:lensys/evaluacion/presentation/screens/detalles_evaluacion.dart';
import 'package:lensys/evaluacion/application/tabla_datos.dart';
import 'package:lensys/evaluacion/domain/scoring_service.dart';
import 'package:lensys/evaluacion/domain/shingo_catalogo.dart';
import 'package:lensys/evaluacion/domain/texto.dart';
import 'package:lensys/evaluacion/presentation/widgets/drawer_lensys.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lensys/evaluacion/presentation/widgets/tablas/tabla_resultados_dimension.dart';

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
  ConsumerState<TablasDimensionScreen> createState() =>
      _TablasDimensionScreenState();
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
                  // ignore: use_build_context_synchronously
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
                      return TablaResultadosDimension(
                        filas: filas,
                        verticalController: _verticalController,
                        horizontalController: _horizontalController,
                      );
                    }).toList(),
              ),
            ),
          ],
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
}
