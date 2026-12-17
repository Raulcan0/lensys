import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:lensys/lmes/models/empresa.dart';
import 'package:lensys/lmes/models/opcion_multiple.dart';
import 'package:lensys/lmes/models/preguntas.dart';
import 'package:lensys/lmes/screens/tablaresultados.dart';
import 'package:lensys/lmes/services/calculadorlmes.dart';
import 'package:lensys/lmes/services/lmes_service.dart';
import 'package:lensys/lmes/widgets/dropdownopcionmultiple.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PreguntasScreen extends StatefulWidget {
  final List<Tema> temas;
  final Empresa empresa;
  final String evaluacionId;

  const PreguntasScreen({
    super.key,
    required this.temas,
    required this.empresa,
    required this.evaluacionId,
  });

  @override
  State<PreguntasScreen> createState() => _PreguntasScreenState();
}

class _PreguntasScreenState extends State<PreguntasScreen> {
  late List<OpcionMultiple> respuestas;
  late final LmesService _lmesService;
  late final LmesCrudService _crudService;
  int preguntaActual = 0;
  bool _guardando = false;
  bool _notificoErrorAutosave = false;
  Future<void> _colaAutosave = Future<void>.value();

  Tema get _temaActual => widget.temas[preguntaActual];

  String get _draftKey => 'lmes_draft_${widget.evaluacionId}';
  String get _draftIndexKey => '${_draftKey}_index';

  @override
  void initState() {
    super.initState();
    _lmesService = LmesService();
    _crudService = LmesCrudService();
    respuestas = List<OpcionMultiple>.filled(
      widget.temas.length,
      OpcionMultiple.f,
      growable: false,
    );
    _cargarDatosIniciales();
  }

  Future<void> _cargarDatosIniciales() async {
    try {
      final remoto = await _crudService.cargarRespuestas(widget.evaluacionId);

      if (remoto.isNotEmpty) {
        final nuevas = List<OpcionMultiple>.from(respuestas);

        for (int i = 0; i < widget.temas.length; i++) {
          final preguntaId = widget.temas[i].id;

          if (remoto.containsKey(preguntaId)) {
            nuevas[i] = remoto[preguntaId]!;
          }
        }

        if (!mounted) return;

        setState(() {
          respuestas = nuevas;
        });

        return;
      }
    } catch (_) {
      // fallback abajo
    }

    // fallback local
    await _cargarBorradorLocal();
  }

  Future<void> _cargarBorradorLocal() async {
    final prefs = await SharedPreferences.getInstance();
    final rawRespuestas = prefs.getString(_draftKey);
    final rawIndex = prefs.getInt(_draftIndexKey);

    if (rawRespuestas == null) return;

    try {
      final decoded = jsonDecode(rawRespuestas);
      if (decoded is! List) return;

      final restauradas = List<OpcionMultiple>.generate(widget.temas.length, (
        i,
      ) {
        if (i >= decoded.length) return OpcionMultiple.f;
        final value = (decoded[i] as num?)?.toInt();
        return OpcionMultiple.fromValor(value ?? 0);
      }, growable: false);

      if (!mounted) return;

      setState(() {
        respuestas = restauradas;
        if (rawIndex != null) {
          preguntaActual = rawIndex.clamp(0, widget.temas.length - 1);
        }
      });
    } catch (_) {
      // Si el borrador está corrupto no rompemos el flujo.
    }
  }

  Future<void> _guardarBorradorLocal() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = jsonEncode(
      respuestas.map((opcion) => opcion.valor).toList(growable: false),
    );
    await prefs.setString(_draftKey, raw);
    await prefs.setInt(_draftIndexKey, preguntaActual);
  }

  Future<void> _limpiarBorradorLocal() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_draftKey);
    await prefs.remove(_draftIndexKey);
  }

  Future<void> _siguientePregunta() async {
    if (preguntaActual < widget.temas.length - 1) {
      setState(() => preguntaActual++);
      await _guardarBorradorLocal();
    } else {
      await _finalizarEvaluacion();
    }
  }

  void _guardarAutomaticoPregunta(int index) {
    if (index < 0 || index >= widget.temas.length) return;

    final preguntaId = widget.temas[index].id;
    final respuesta = respuestas[index];

    _colaAutosave = _colaAutosave.then((_) async {
      try {
        await _crudService.guardarRespuesta(
          widget.evaluacionId,
          preguntaId,
          respuesta,
        );

        final total = respuestas.fold<int>(0, (sum, item) => sum + item.valor);
        await _crudService.actualizarTotal(
          widget.evaluacionId,
          total.toDouble(),
        );
        _notificoErrorAutosave = false;
      } catch (_) {
        await _guardarBorradorLocal();
        if (mounted && !_notificoErrorAutosave) {
          _notificoErrorAutosave = true;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'No se pudo guardar automaticamente en servidor. Se conserva borrador local.',
              ),
            ),
          );
        }
      }
    });
  }

  void _preguntaAnterior() {
    if (preguntaActual > 0) {
      setState(() => preguntaActual--);
      _guardarBorradorLocal();
    }
  }

  void _verAvanceParcial() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder:
            (_) => WeightedTableScreen(
              respuestasEvaluacion: respuestas
                  .map((respuesta) => respuesta.valor.toDouble())
                  .toList(growable: false),
              temas: widget.temas,
              titulo: 'Avance parcial LMES',
            ),
      ),
    );
  }

  Future<void> _finalizarEvaluacion() async {
    if (_guardando) return;

    setState(() {
      _guardando = true;
    });

    final respuestasEvaluacion = List<OpcionMultiple>.from(respuestas);
    final total = respuestasEvaluacion.fold<int>(
      0,
      (sum, respuesta) => sum + respuesta.valor,
    );

    var guardadoRemoto = true;
    String? errorRemoto;
    try {
      await _colaAutosave;
      await _crudService.guardarRespuestas(widget.evaluacionId, {
        for (int i = 0; i < widget.temas.length; i++)
          widget.temas[i].id: respuestasEvaluacion[i],
      });
      await _crudService.actualizarTotal(widget.evaluacionId, total.toDouble());
      await _limpiarBorradorLocal();
    } catch (e) {
      guardadoRemoto = false;
      errorRemoto = e.toString();
      await _guardarBorradorLocal();
    }

    if (!mounted) return;

    if (!guardadoRemoto) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'No se pudo guardar en servidor: ${errorRemoto ?? 'Error desconocido'}. Se conservó borrador local.',
          ),
        ),
      );
    }

    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder:
            (_) => WeightedTableScreen(
              respuestasEvaluacion: respuestasEvaluacion
                  .map((respuesta) => respuesta.valor.toDouble())
                  .toList(growable: false),
              temas: widget.temas,
              titulo: 'Resultados LMES - ${widget.empresa.nombre}',
            ),
      ),
    );
  }

  @override
  void dispose() {
    _guardarBorradorLocal();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tema = _temaActual;
    final seccionCanonica = _lmesService.normalizarSeccion(tema.seccion);
    final temaCanonico = _lmesService.normalizarSeccion(tema.nombre);
    final progreso = ((preguntaActual + 1) / widget.temas.length * 100)
        .toStringAsFixed(0);
    final benchmark = tema.benchmark.trim();

    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (_, _) {
        _guardarBorradorLocal();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          title: Text('Pregunta ${preguntaActual + 1}/${widget.temas.length}'),
          actions: [
            IconButton(
              tooltip: 'Ver avance por secciones',
              onPressed: _verAvanceParcial,
              icon: const Icon(Icons.bar_chart),
            ),
          ],
          elevation: 0,
        ),
        body: Column(
          children: [
            LinearProgressIndicator(
              value: (preguntaActual + 1) / widget.temas.length,
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(14),
                child: DefaultTextStyle.merge(
                  style: const TextStyle(fontSize: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Chip(label: Text(seccionCanonica)),
                      if (benchmark.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color:
                                Theme.of(
                                  context,
                                ).colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: Theme.of(context).dividerColor,
                            ),
                          ),
                          child: Text(
                            benchmark,
                            style: const TextStyle(fontSize: 16),
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      Text(
                        temaCanonico,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 18),
                      if (tema.preguntas.isNotEmpty) ...[
                        const Text(
                          'Preguntas guia',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 16),
                        ...tema.preguntas.map(
                          (guia) => Padding(
                            padding: const EdgeInsets.only(bottom: 1),
                            child: Text('• $guia'),
                          ),
                        ),
                        const SizedBox(height: 18),
                      ],
                      OpcionMultipleDropdown(
                        initialValue: respuestas[preguntaActual],
                        onChanged: (valor) {
                          final index = preguntaActual;
                          setState(() {
                            respuestas[index] = valor;
                          });
                          _guardarBorradorLocal();
                          _guardarAutomaticoPregunta(index);
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  ElevatedButton(
                    onPressed: preguntaActual > 0 ? _preguntaAnterior : null,
                    child: const Text('Anterior'),
                  ),
                  Text(
                    'Progreso: $progreso%',
                    style: const TextStyle(fontSize: 16),
                  ),
                  ElevatedButton(
                    onPressed:
                        _guardando
                            ? null
                            : () async {
                              await _siguientePregunta();
                            },
                    child: Text(
                      preguntaActual < widget.temas.length - 1
                          ? 'Siguiente'
                          : 'Finalizar',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
