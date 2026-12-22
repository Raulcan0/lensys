// ignore_for_file: use_build_context_synchronously

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lensys/evaluacion/domain/models/empresa.dart';
import 'package:lensys/evaluacion/presentation/screens/asociado_screen.dart';
import 'package:lensys/evaluacion/presentation/screens/empresas_screen.dart';
import 'package:lensys/evaluacion/domain/scoring_service.dart';
import 'package:lensys/evaluacion/presentation/screens/shingo_result.dart'
    as shingo_screen;
import 'package:lensys/evaluacion/presentation/screens/tabla_resumen_global.dart';
import 'package:lensys/evaluacion/application/modelo_evaluacion.dart';
import 'package:lensys/evaluacion/application/repositorios.dart';
import 'package:lensys/evaluacion/application/shingo_resultados.dart';
import 'package:lensys/evaluacion/application/tabla_datos.dart';
import 'package:lensys/evaluacion/data/evaluacion_finalizada.dart';
import 'package:lensys/evaluacion/presentation/widgets/drawer_lensys.dart';
import 'package:lensys/evaluacion/presentation/widgets/indicador_sincronizacion.dart';
import 'package:lensys/evaluacion/application/sincronizacion.dart';
import 'package:lensys/evaluacion/presentation/screens/chat_screen.dart';
import 'package:lensys/evaluacion/presentation/screens/documentos_evaluacion_screen.dart';
import 'package:lensys/evaluacion/presentation/screens/prereporte_screen.dart';

class DimensionesScreen extends ConsumerStatefulWidget {
  final Empresa empresa;
  final String evaluacionId;

  const DimensionesScreen({
    super.key,
    required this.empresa,
    required this.evaluacionId,
  });

  @override
  ConsumerState<DimensionesScreen> createState() => _DimensionesScreenState();
}

class _DimensionesScreenState extends ConsumerState<DimensionesScreen> {
  /// Icono y color de cada dimensión del modelo Shingo.
  static const _estiloDimension = {
    '1': (Icons.group, Color.fromARGB(255, 122, 141, 245)),
    '2': (Icons.update, Color.fromARGB(255, 67, 78, 141)),
    '3': (Icons.business, Color.fromARGB(255, 14, 24, 78)),
  };

  bool _evaluacionFinalizada = false;

  @override
  void initState() {
    super.initState();
    _verificarEstadoEvaluacion();
    // Riverpod no permite cambiar providers mientras se construye la
    // pantalla, por eso se hace después del primer frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Siempre consulta Supabase al abrir: otro usuario pudo haber elegido
      // o cambiado la evaluación de esta empresa.
      // Aprovecha para subir lo que se haya guardado sin conexión.
      ref.read(sincronizacionProvider.notifier).sincronizar();
      // Carga las calificaciones de ESTA empresa y escucha cambios: el
      // asistente de IA y el prereporte las usan (antes solo se cargaban al
      // abrir la pantalla de tablas y podían ser de otra empresa).
      ref
          .read(tablaDatosProvider.notifier)
          .sincronizarEmpresa(widget.empresa.id)
          .catchError((Object e) => debugPrint('Sin sincronizar: $e'));
      ref.read(evaluacionAutoSyncProvider).iniciarEscucha(widget.empresa.id);
      // Deja descargados los asociados para poder evaluar sin conexión.
      ref
          .read(asociadoRepositoryProvider)
          .getAsociadosPorEmpresa(widget.empresa.id)
          .ignore();
    });
  }

  Future<void> _verificarEstadoEvaluacion() async {
    final prefs = await SharedPreferences.getInstance();
    final porEmpresa = await EvaluacionFinalizada.esFinalizada(
      widget.empresa.id,
    );
    if (!mounted) return;
    setState(() {
      _evaluacionFinalizada =
          porEmpresa ||
          (prefs.getBool('evaluacion_finalizada_${widget.evaluacionId}') ??
              false);
    });
  }

  Future<void> _guardarProgreso() async {
    final cache = ref.read(evaluacionCacheProvider);
    final tabla = ref.read(tablaDatosProvider).tabla;
    await ref
        .read(evaluacionRepositoryProvider)
        .guardarEvaluacionDraft(widget.evaluacionId);
    await cache.guardarPendiente(widget.evaluacionId);
    await cache.guardarTablas(tabla);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Progreso guardado localmente')),
    );
  }

  Future<void> _reabrirEvaluacion() async {
    await EvaluacionFinalizada.reabrir(widget.empresa.id);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('evaluacion_finalizada_${widget.evaluacionId}');
    if (!mounted) return;
    setState(() => _evaluacionFinalizada = false);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Evaluación reabierta')));
  }

  Future<void> _finalizarEvaluacion() async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: const Text('Finalizar evaluación'),
            content: Text(
              'Se cerrará la evaluación de ${widget.empresa.nombre} en este '
              'dispositivo y ya no se podrán agregar ni cambiar calificaciones. '
              'Las calificaciones guardadas no se borran.\n\n¿Deseas finalizarla?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancelar'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Finalizar'),
              ),
            ],
          ),
    );
    if (confirmar != true) return;
    try {
      final cache = ref.read(evaluacionCacheProvider);
      final tablaDatos = ref.read(tablaDatosProvider.notifier);
      final shingo = ref.read(shingoProvider.notifier);
      final autoSync = ref.read(evaluacionAutoSyncProvider);
      final prefs = await SharedPreferences.getInstance();

      // NO tocar Supabase: sólo limpiar estado local/UI para iniciar de 0.
      // marcar localmente la evaluación como finalizada
      await prefs.setBool('evaluacion_finalizada_${widget.evaluacionId}', true);
      // La marca que se respeta al volver a abrir la empresa.
      await EvaluacionFinalizada.marcar(widget.empresa.id);
      if (mounted) setState(() => _evaluacionFinalizada = true);

      // guardar en historial local si no está
      final historial = prefs.getStringList('empresas_historial') ?? [];
      if (!historial.contains(widget.empresa.id)) {
        historial.add(widget.empresa.id);
        await prefs.setStringList('empresas_historial', historial);
      }

      // limpieza local completa (SharedPreferences + tablas cache)
      await cache.limpiarEvaluacionCompleta();

      // Reiniciar tablas en memoria y persistir estado vacío
      await tablaDatos.vaciar();

      // Limpiar observaciones/hojas Shingo almacenadas localmente (no tocar DB remota)
      try {
        await cache.limpiarObservaciones();
      } catch (_) {}

      // Reset en memoria de las hojas Shingo y persistir vacío
      try {
        shingo.reiniciar();
        await shingo.guardar();
      } catch (_) {}

      // Detener suscripciones locales (si existieran) y resetear notifiers en memoria
      try {
        autoSync.detenerEscucha();
      } catch (_) {}

      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Evaluación finalizada')));
        await Future.delayed(const Duration(milliseconds: 600));
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const EmpresasScreen()),
          (route) => false,
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al finalizar evaluación: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final GlobalKey<ScaffoldState> scaffoldKey = GlobalKey<ScaffoldState>();

    return Scaffold(
      key: scaffoldKey,
      drawer: const SizedBox(width: 300, child: ChatWidgetDrawer()),
      appBar: AppBar(
        backgroundColor: const Color(0xFF003056),
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (_) => const EmpresasScreen()),
            );
          },
        ),
        title: Text(
          'Dimensiones - ${widget.empresa.nombre}',
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 20,
            color: Colors.white,
          ),
        ),
        actions: [
          const IndicadorSincronizacion(),
          IconButton(
            icon: const Icon(Icons.menu, color: Colors.white),
            onPressed: () => scaffoldKey.currentState?.openEndDrawer(),
          ),
        ],
      ),
      endDrawer: const DrawerLensys(),
      // La estructura Shingo es fija: siempre la evaluación estándar.
      body: _contenido(const SeleccionModelo.estandar(), sinConexion: false),
    );
  }

  /// Dimensiones del modelo elegido, resultados, score final y botones.
  Widget _contenido(SeleccionModelo seleccion, {required bool sinConexion}) {
    final modeloAsync = ref.watch(modeloEvaluacionProvider(widget.empresa.id));
    final modelo = modeloAsync.value;
    if (modeloAsync.hasError) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('No se pudo leer la evaluación: ${modeloAsync.error}'),
            ],
          ),
        ),
      );
    }
    if (modelo == null) {
      return const Center(child: CircularProgressIndicator());
    }

    const cardHeight = 150.0;
    final finalizada = _evaluacionFinalizada;
    return Column(
      children: [
        if (sinConexion)
          const MaterialBanner(
            leading: Icon(Icons.cloud_off),
            content: Text(
              'Sin conexión: se usa la evaluación descargada en este '
              'dispositivo. Para cambiarla necesitas conexión.',
            ),
            actions: [SizedBox.shrink()],
          ),
        // Prereporte con IA. Antes los botones iban en el "trailing" del
        // ListTile: no caben ahí y rompían el diseño de la pantalla (los
        // botones de Guardar y Finalizar dejaban de verse).
        Card(
          margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: Row(
              children: [
                const Icon(Icons.auto_awesome, color: Color(0xFF003056)),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'Prereporte con IA',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                TextButton(
                  onPressed:
                      () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder:
                              (_) => DocumentosEvaluacionScreen(
                                empresa: widget.empresa,
                              ),
                        ),
                      ),
                  child: const Text('Documentos'),
                ),
                TextButton(
                  onPressed:
                      () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder:
                              (_) => PrereporteScreen(empresa: widget.empresa),
                        ),
                      ),
                  child: const Text('Prereporte'),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: ListView(
            children: [
              for (final id in modelo.dimensiones)
                SizedBox(
                  height: cardHeight,
                  child: _buildCard(
                    icon: _estiloDimension[id]!.$1,
                    color: _estiloDimension[id]!.$2,
                    title: modelo.nombresDimension[id]!,
                    child: FutureBuilder<double>(
                      future: ref
                          .read(evaluacionRepositoryProvider)
                          .obtenerProgresoDimension(
                            widget.empresa.id,
                            id,
                            totalComportamientos: modelo.totalComportamientos(
                              id,
                            ),
                          ),
                      builder: (context, snapshot) {
                        final progreso = (snapshot.data ?? 0.0).clamp(0.0, 1.0);
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            LinearProgressIndicator(
                              value: progreso,
                              minHeight: 8,
                              backgroundColor: const Color.fromARGB(
                                255,
                                156,
                                156,
                                156,
                              ),
                              color: _estiloDimension[id]!.$2,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${(progreso * 100).toStringAsFixed(1)}% completado',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ],
                        );
                      },
                    ),
                    onTap:
                        finalizada
                            ? null
                            : () async {
                              await Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder:
                                      (_) => AsociadoScreen(
                                        nombreDimension:
                                            modelo.nombresDimension[id]!,
                                        empresa: widget.empresa,
                                        dimensionId: id,
                                        evaluacionId: widget.evaluacionId,
                                      ),
                                ),
                              );
                              if (mounted) setState(() {});
                            },
                  ),
                ),
              SizedBox(
                height: cardHeight,
                child: _buildCard(
                  icon: Icons.insert_chart,
                  color: const Color.fromARGB(255, 27, 31, 66),
                  title: 'EVALUACION RESULTADOS',
                  onTap:
                      finalizada
                          ? null
                          : () async {
                            await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder:
                                    (_) => shingo_screen.ShingoCategorias(
                                      empresa: widget.empresa,
                                      evaluacionId: widget.evaluacionId,
                                    ),
                              ),
                            );
                            if (mounted) setState(() {});
                          },
                ),
              ),
              SizedBox(
                height: cardHeight,
                child: _buildCard(
                  icon: Icons.assignment_turned_in,
                  color: const Color.fromARGB(255, 2, 33, 58),
                  title: 'EVALUACION FINAL',
                  onTap:
                      finalizada
                          ? null
                          : () {
                            final promedios =
                                ScoringService.promediosPorDimensionYCargo(
                                  ref.read(tablaDatosProvider).tabla,
                                );
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder:
                                    (_) => TablaResumenGlobal(
                                      promediosPorDimension: promedios,
                                    ),
                              ),
                            );
                          },
                ),
              ),
            ],
          ),
        ),
        // Si la evaluación está finalizada, los botones se ven deshabilitados:
        // se avisa y se ofrece reabrirla aquí mismo.
        if (finalizada)
          Container(
            width: double.infinity,
            color: const Color(0xFFE8F5E9),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                const Icon(Icons.lock_outline, color: Colors.green),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Evaluación finalizada: no se puede calificar ni guardar.',
                  ),
                ),
                TextButton(
                  onPressed: _reabrirEvaluacion,
                  child: const Text('Reabrir'),
                ),
              ],
            ),
          ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: Wrap(
              alignment: WrapAlignment.spaceEvenly,
              spacing: 16,
              runSpacing: 8,
              children: [
                ElevatedButton.icon(
                  icon: const Icon(Icons.save),
                  label: const Text('Guardar'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF003056),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 14,
                    ),
                  ),
                  onPressed: finalizada ? null : _guardarProgreso,
                ),
                ElevatedButton.icon(
                  icon: const Icon(Icons.check_circle),
                  label: const Text('Finalizar evaluación'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 14,
                    ),
                  ),
                  onPressed: finalizada ? null : _finalizarEvaluacion,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCard({
    required IconData icon,
    required Color color,
    required String title,
    Widget? child,
    VoidCallback? onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Card(
        elevation: 4,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icon, color: color, size: 36),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        title,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                if (child != null) ...[const SizedBox(height: 10), child],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Primera vez que se abre la evaluación de una empresa: elegir entre la
/// evaluación estándar y un JSON personalizado.
