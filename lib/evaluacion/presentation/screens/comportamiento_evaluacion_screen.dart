// ignore_for_file: use_build_context_synchronously

import 'dart:io';
import 'dart:typed_data';
import 'package:lensys/evaluacion/domain/models/calificacion.dart';
import 'package:lensys/evaluacion/domain/shingo_catalogo.dart';
import 'package:lensys/evaluacion/domain/texto.dart';
import 'package:lensys/evaluacion/application/repositorios.dart';
import 'package:lensys/evaluacion/application/sincronizacion.dart';
import 'package:lensys/evaluacion/application/tabla_datos.dart';
import 'package:lensys/evaluacion/presentation/screens/sistemas_asociados_screen.dart';
import 'package:lensys/evaluacion/presentation/widgets/drawer_lensys.dart';
import 'package:lensys/evaluacion/application/text_size_provider.dart';
import 'package:flutter/material.dart';
import 'package:lensys/evaluacion/presentation/widgets/comportamiento/analisis_asistente_sheet.dart';
import 'package:lensys/evaluacion/presentation/widgets/comportamiento/asistente_evaluacion_sheet.dart';
import 'package:lensys/evaluacion/presentation/widgets/comportamiento/boton_evaluacion.dart';
import 'package:lensys/evaluacion/presentation/widgets/comportamiento/panel_asistente_comportamiento.dart';
import 'package:lensys/evaluacion/data/asistente_repository.dart';
import 'package:lensys/evaluacion/presentation/widgets/comportamiento/lentes_rol.dart';
import 'package:lensys/evaluacion/presentation/widgets/comportamiento/sistemas_seleccionados.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';

import 'package:lensys/evaluacion/domain/models/principio_json.dart';
import 'package:lensys/evaluacion/domain/models/asociado.dart';

class ComportamientoEvaluacionScreen extends ConsumerStatefulWidget {
  final PrincipioJson principio;
  final Asociado asociado;
  final String evaluacionId;
  final String dimensionId; // puede venir "d1" o "1"
  final String empresaId;
  final Calificacion? calificacionExistente;

  const ComportamientoEvaluacionScreen({
    super.key,
    required this.principio,
    required this.asociado,
    required this.evaluacionId,
    required this.dimensionId,
    required this.empresaId,
    this.calificacionExistente,
  });

  @override
  ConsumerState<ComportamientoEvaluacionScreen> createState() =>
      _ComportamientoEvaluacionScreenState();
}

class _ComportamientoEvaluacionScreenState
    extends ConsumerState<ComportamientoEvaluacionScreen> {
  late final calificacionService = ref.read(calificacionRepositoryProvider);
  final _picker = ImagePicker();
  final _scaffoldKey = GlobalKey<ScaffoldState>();

  late int calificacion;
  final observacionController = TextEditingController();
  List<String> sistemasSeleccionados = [];

  /// Hallazgos propuestos por el asistente que el consultor dejó marcados.
  List<HallazgoSugerido> _hallazgosAceptados = const [];

  /// Lo que el asistente necesita saber de la pantalla.
  Map<String, dynamic> _actualParaAsistente() => {
    'dimensionId': widget.dimensionId,
    'principio': widget.principio.nombre,
    'comportamiento':
        widget.principio.benchmarkComportamiento.split(':').first.trim(),
    'cargo': widget.asociado.cargo,
    'puesto': widget.asociado.puesto,
    'calificacionPropuesta': calificacion,
    'observacionBorrador': observacionController.text.trim(),
    'sistemas': sistemasSeleccionados,
  };
  bool isSaving = false;
  String? evidenciaUrl;

  /// Evidencia tomada sin conexión: se sube junto con la calificación.
  String? evidenciaLocal;

  @override
  void initState() {
    super.initState();
    if (widget.calificacionExistente != null) {
      final c = widget.calificacionExistente!;
      calificacion = c.puntaje;
      observacionController.text = c.observaciones ?? '';
      sistemasSeleccionados = List<String>.from(c.sistemas);
      evidenciaUrl = c.evidenciaUrl;
    } else {
      calificacion = 0;
    }
  }

  Future<void> _saveSelectedSystems(List<String> selected) async {
    setState(() => sistemasSeleccionados = List.from(selected));
    // Sincroniza la dimensión actual para todos los dispositivos de la empresa
  }

  void _showAlert(String title, String message) {
    showDialog<void>(
      context: context,
      builder:
          (_) => AlertDialog(
            title: Text(title),
            content: SingleChildScrollView(child: Text(message)),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Cerrar'),
              ),
            ],
          ),
    );
  }

  Future<void> _takePhoto() async {
    try {
      final XFile? photo = await _picker.pickImage(source: ImageSource.gallery);
      if (photo == null) return;
      final Uint8List bytes = await photo.readAsBytes();
      final evidencia = await calificacionService.guardarEvidencia(bytes);
      setState(() {
        evidenciaUrl = evidencia.url ?? evidenciaUrl;
        evidenciaLocal = evidencia.rutaLocal;
      });
      _showAlert(
        'Evidencia',
        evidencia.url != null
            ? 'Imagen subida correctamente.'
            : 'Sin conexión: la imagen se guardó en el dispositivo y se subirá '
                'junto con la calificación al recuperar la conexión.',
      );
    } catch (e) {
      _showAlert('Error', 'No se pudo obtener la imagen: $e');
    }
  }

  Future<void> _guardarEvaluacion() async {
    final tablaDatos = ref.read(tablaDatosProvider.notifier);
    final obs = observacionController.text.trim();
    if (obs.isEmpty) {
      _showAlert('Validación', 'Debes escribir una observación.');
      return;
    }
    if (sistemasSeleccionados.isEmpty) {
      _showAlert('Validación', 'Selecciona al menos un sistema.');
      return;
    }

    setState(() => isSaving = true);
    try {
      final nombreComp =
          widget.principio.benchmarkComportamiento.split(':').first.trim();
      // Normalizar principio y cargo para guardado (mantener texto legible)
      final principioNorm = normalizarTitulo(widget.principio.nombre);
      final cargoNorm = normalizarTitulo(widget.asociado.cargo);
      final dimIdNum = ShingoCatalogo.numeroDimension(widget.dimensionId);

      // Buscar calificación existente si no vino por parámetro
      final existente =
          widget.calificacionExistente ??
          await calificacionService.getCalificacionExistente(
            idAsociado: widget.asociado.id,
            idEmpresa: widget.empresaId,
            idDimension: dimIdNum,
            comportamiento: nombreComp,
          );

      // Si existe y no se venía desde "editar", pedir confirmación
      bool editar = existente != null;
      if (existente != null && widget.calificacionExistente == null) {
        final resp = await showDialog<bool>(
          context: context,
          builder:
              (_) => AlertDialog(
                title: const Text('Modificar calificación'),
                content: const Text(
                  'Ya existe una calificación para este comportamiento. ¿Deseas modificarla?',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('No'),
                  ),
                  ElevatedButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('Sí'),
                  ),
                ],
              ),
        );
        editar = resp ?? false;
      }

      final calObj = Calificacion(
        id: existente?.id ?? const Uuid().v4(),
        idAsociado: widget.asociado.id,
        idEmpresa: widget.empresaId,
        idDimension: dimIdNum,
        comportamiento: nombreComp,
        puntaje: calificacion,
        cargo: cargoNorm,
        fechaEvaluacion: DateTime.now(),
        observaciones: obs,
        sistemas: sistemasSeleccionados,
        evidenciaUrl: evidenciaUrl,
        principioNombre: principioNorm,
      );

      if (existente != null && !editar) {
        setState(() => isSaving = false);
        return;
      }
      // Con conexión va directo al servidor; sin conexión queda en el
      // dispositivo y se sube sola al recuperar la conexión.
      final enServidor = await calificacionService.guardar(
        calObj,
        evidenciaLocal: evidenciaLocal,
      );
      await ref.read(sincronizacionProvider.notifier).actualizarPendientes();
      // Hallazgos aceptados del asistente: no bloquean el guardado.
      if (_hallazgosAceptados.isNotEmpty) {
        try {
          await ref
              .read(asistenteRepositoryProvider)
              .guardarHallazgos(
                empresaId: widget.empresaId,
                actual: _actualParaAsistente(),
                hallazgos: _hallazgosAceptados,
                calificacionId: calObj.id,
                asociadoId: widget.asociado.id,
              );
        } catch (e) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'La calificación se guardó, pero no los hallazgos del '
                  'asistente: $e',
                ),
              ),
            );
          }
        }
      }
      if (!enServidor && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Sin conexión: la calificación se guardó en el dispositivo y se '
              'subirá automáticamente al recuperar la conexión.',
            ),
          ),
        );
      }

      // Actualiza tabla en memoria y cache (esto ya togglea dataChanged)
      await tablaDatos.actualizarDato(
        widget.evaluacionId,
        dimension: ShingoCatalogo.claveInternaDesde(widget.dimensionId),
        comportamiento: nombreComp,
        cargo: cargoNorm,
        valor: calificacion,
        sistemas: sistemasSeleccionados,
        dimensionId: widget.dimensionId, // guarda el crudo ("d1"/"1")
        asociadoId: widget.asociado.id,
        observaciones: obs,
        principio: principioNorm,
      ); // Sincroniza la dimensión en todos los dispositivos automáticamente

      // El asistente analiza todo lo capturado y dice qué evaluar después.
      if (mounted) {
        setState(() => isSaving = false);
        await mostrarAnalisisTrasGuardar(
          context,
          empresaId: widget.empresaId,
          calificacionGuardada: {
            'dimensionId': widget.dimensionId,
            'principio': principioNorm,
            'comportamiento': nombreComp,
            'cargo': cargoNorm,
            'calificacion': calificacion,
            'observacion': obs,
            'sistemas': sistemasSeleccionados,
          },
        );
      }

      if (mounted) Navigator.pop(context, nombreComp);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al guardar: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => isSaving = false);
    }
  }

  // ---------- UI de lentes ----------
  @override
  Widget build(BuildContext context) {
    final textSize = ref.watch(textSizeProvider);
    final double scaleFactor = textSize / 14.0;

    final desc =
        widget.principio.calificaciones['C$calificacion'] ??
        'Desliza para agregar una calificación';

    return Scaffold(
      key: _scaffoldKey,
      endDrawer: const DrawerLensys(),
      appBar: AppBar(
        backgroundColor: const Color(0xFF003056),
        centerTitle: true,
        title: Column(
          children: [
            Text(
              widget.principio.nombre,
              style: TextStyle(color: Colors.white, fontSize: 20 * scaleFactor),
            ),
            Text(
              widget.principio.benchmarkComportamiento.split(':').first.trim(),
              style: TextStyle(color: Colors.white, fontSize: 14 * scaleFactor),
            ),
          ],
        ),
        iconTheme: const IconThemeData(color: Colors.white),
        actions: [
          IconButton(
            icon: const Icon(Icons.menu),
            onPressed: () => _scaffoldKey.currentState?.openEndDrawer(),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Benchmark text
            Text(
              'Benchmark: ${widget.principio.benchmarkPorNivel}',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 14 * scaleFactor,
              ),
            ),
            const SizedBox(height: 8),
            // Guía y Sistemas asociados
            Row(
              children: [
                Expanded(
                  child: BotonEvaluacion(
                    icono: Icons.help_outline,
                    texto: 'Guía',
                    scaleFactor: scaleFactor,
                    onPressed:
                        () => _showAlert('Guía', widget.principio.preguntas),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: BotonEvaluacion(
                    icono: Icons.settings,
                    texto: 'Sistemas asociados',
                    scaleFactor: scaleFactor,
                    onPressed:
                        isSaving
                            ? null
                            : () async {
                              final seleccion = await showModalBottomSheet<
                                List<String>
                              >(
                                context: context,
                                isScrollControlled: true,
                                builder:
                                    (_) => SistemasScreen(
                                      onSeleccionar:
                                          (s) => Navigator.pop(
                                            context,
                                            s
                                                .map(
                                                  (e) => e['nombre'].toString(),
                                                )
                                                .toList(),
                                          ),
                                    ),
                              );
                              if (seleccion != null) {
                                await _saveSelectedSystems(seleccion);
                              }
                            },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: BotonEvaluacion(
                icono: Icons.auto_awesome,
                texto: 'Asistente de evaluación',
                scaleFactor: scaleFactor,
                onPressed:
                    () => mostrarAsistenteEvaluacion(
                      context,
                      empresaId: widget.empresaId,
                      leerActual:
                          () => {
                            'dimensionId': widget.dimensionId,
                            'principio': widget.principio.nombre,
                            'comportamiento':
                                widget.principio.benchmarkComportamiento
                                    .split(':')
                                    .first
                                    .trim(),
                            'cargo': widget.asociado.cargo,
                            'calificacionPropuesta': calificacion,
                            'observacionBorrador':
                                observacionController.text.trim(),
                          },
                    ),
              ),
            ),
            PanelAsistenteComportamiento(
              empresaId: widget.empresaId,
              scaleFactor: scaleFactor,
              leerActual: _actualParaAsistente,
              leerNotas: () => observacionController.text,
              onUsarCalificacion:
                  (v) => setState(() => calificacion = v.clamp(0, 5)),
              onHallazgosAceptados: (h) => _hallazgosAceptados = h,
            ),
            const SizedBox(height: 20),

            if (evidenciaLocal != null) ...[
              Image.file(File(evidenciaLocal!), height: 200 * scaleFactor),
              const SizedBox(height: 16),
            ] else if (evidenciaUrl != null) ...[
              Image.network(
                evidenciaUrl!,
                height: 200 * scaleFactor,
                errorBuilder:
                    (_, _, _) => const Text(
                      'Evidencia guardada (se verá al tener conexión)',
                    ),
              ),
              const SizedBox(height: 16),
            ],

            Text(
              'Calificación:',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 14 * scaleFactor,
              ),
            ),
            Slider(
              value: calificacion.toDouble(),
              min: 0,
              max: 5,
              divisions: 5,
              label: calificacion.toString(),
              activeColor: const Color(0xFF003056),
              inactiveColor: const Color(0xFF003056).withAlpha(77),
              onChanged:
                  isSaving
                      ? null
                      : (v) => setState(() => calificacion = v.round()),
            ),
            Text(desc, style: TextStyle(fontSize: 14 * scaleFactor)),
            const SizedBox(height: 16),

            BotonEvaluacion(
              icono: Icons.remove_red_eye,
              texto: 'Ver lentes de madurez',
              scaleFactor: scaleFactor,
              onPressed: () => mostrarLentesRolDialog(context),
            ),

            // Evidencia esperada (evaluaciones personalizadas)
            if (widget.principio.evidencia.isNotEmpty) ...[
              const SizedBox(height: 8),
              BotonEvaluacion(
                icono: Icons.fact_check_outlined,
                texto: 'Evidencia esperada',
                scaleFactor: scaleFactor,
                onPressed:
                    () => _showAlert(
                      'Evidencia esperada',
                      widget.principio.evidencia.map((e) => '• $e').join('\n'),
                    ),
              ),
            ],

            // Sugeridos por comportamiento
            if (ShingoCatalogo.sistemasRecomendadosPorComportamiento
                .containsKey(
                  widget.principio.benchmarkComportamiento
                      .split(':')
                      .first
                      .trim(),
                )) ...[
              const SizedBox(height: 8),
              Text(
                ShingoCatalogo
                    .sistemasRecomendadosPorComportamiento[widget
                        .principio
                        .benchmarkComportamiento
                        .split(':')
                        .first
                        .trim()]!
                    .replaceAll('\\n', ', '),
                style: TextStyle(
                  color: const Color(0xFF003056),
                  fontSize: 13 * scaleFactor,
                  fontWeight: FontWeight.bold,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],

            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: observacionController,
                    minLines: 3,
                    maxLines: 8,
                    enabled: !isSaving,
                    decoration: const InputDecoration(
                      hintText:
                          'Notas: lo que observaste y lo que te respondieron...',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  icon: const Icon(Icons.camera_alt, size: 28),
                  onPressed: isSaving ? null : _takePhoto,
                ),
              ],
            ),

            if (sistemasSeleccionados.isNotEmpty)
              SistemasSeleccionados(
                sistemas: sistemasSeleccionados,
                scaleFactor: scaleFactor,
                onQuitar:
                    (s) => _saveSelectedSystems(
                      List<String>.from(sistemasSeleccionados)..remove(s),
                    ),
              ),

            const SizedBox(height: 24),
            Center(
              child: ElevatedButton.icon(
                icon:
                    isSaving
                        ? SizedBox(
                          width: 20 * scaleFactor,
                          height: 20 * scaleFactor,
                          child: const CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                        : const Icon(Icons.save, color: Colors.white),
                label: Text(
                  isSaving ? 'Guardando...' : 'Guardar Evaluación',
                  style: TextStyle(fontSize: 14 * scaleFactor),
                ),
                onPressed: isSaving ? null : _guardarEvaluacion,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF003056),
                  foregroundColor: Colors.white,
                  padding: EdgeInsets.symmetric(
                    horizontal: 30 * scaleFactor,
                    vertical: 15 * scaleFactor,
                  ),
                  side: const BorderSide(color: Color(0xFF003056), width: 2),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8.0),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
