import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lensys/evaluacion/application/repositorios.dart';
import 'package:lensys/evaluacion/data/asistente_repository.dart';
import 'package:lensys/evaluacion/data/conexion.dart';
import 'package:lensys/evaluacion/presentation/widgets/comportamiento/analisis_asistente_sheet.dart';

const _azul = Color(0xFF003056);

/// Abre el chat del asistente de evaluación sobre la pantalla actual.
///
/// [actual] describe lo que el consultor tiene abierto (comportamiento,
/// cargo, calificación propuesta...). [leerActual] se vuelve a leer en cada
/// consulta para enviar la calificación y la observación del momento.
Future<void> mostrarAsistenteEvaluacion(
  BuildContext context, {
  required String empresaId,
  required Map<String, dynamic> Function() leerActual,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder:
        (_) => AsistenteEvaluacionSheet(
          empresaId: empresaId,
          leerActual: leerActual,
        ),
  );
}

class AsistenteEvaluacionSheet extends ConsumerStatefulWidget {
  const AsistenteEvaluacionSheet({
    super.key,
    required this.empresaId,
    required this.leerActual,
  });

  final String empresaId;
  final Map<String, dynamic> Function() leerActual;

  @override
  ConsumerState<AsistenteEvaluacionSheet> createState() =>
      _AsistenteEvaluacionSheetState();
}

class _AsistenteEvaluacionSheetState
    extends ConsumerState<AsistenteEvaluacionSheet> {
  static const _sugerencias = [
    'Analiza la evaluación y dime qué evaluar ahora',
    '¿Qué observo en este comportamiento?',
    '¿Dónde y a quién más debo evaluar?',
    '¿Hay calificaciones que debo revisar?',
  ];

  final _mensajes = <MensajeAsistente>[];
  final _input = TextEditingController();
  final _scroll = ScrollController();
  bool _cargando = false;

  @override
  void initState() {
    super.initState();
    // Al abrir, el asistente analiza la evaluación de inmediato.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _enviar(_sugerencias.first),
    );
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _enviar(String texto) async {
    final t = texto.trim();
    if (t.isEmpty || _cargando) return;
    setState(() {
      _mensajes.add(MensajeAsistente(esUsuario: true, texto: t));
      _cargando = true;
    });
    _input.clear();
    _bajar();
    try {
      final respuesta = await ref
          .read(asistenteRepositoryProvider)
          .consultar(
            empresaId: widget.empresaId,
            actual: widget.leerActual(),
            calificaciones: calificacionesParaAsistente(ref),
            mensajes: _mensajes,
          )
          .timeout(const Duration(seconds: 90));
      _agregarRespuesta(respuesta);
    } on AsistenteException catch (e) {
      _agregarRespuesta(e.mensaje);
    } catch (e) {
      _agregarRespuesta(
        esErrorDeConexion(e)
            ? 'Sin conexión: el asistente necesita internet. Puedes seguir '
                'evaluando y consultarlo al recuperar la conexión.'
            : 'No pude consultar al asistente: $e',
      );
    }
  }

  void _agregarRespuesta(String texto) {
    if (!mounted) return;
    setState(() {
      _mensajes.add(MensajeAsistente(esUsuario: false, texto: texto));
      _cargando = false;
    });
    _bajar();
  }

  void _bajar() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final alto = MediaQuery.of(context).size.height * 0.85;
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SizedBox(
        height: alto,
        child: Column(
          children: [
            Container(
              color: _azul,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  const Icon(Icons.auto_awesome, color: Colors.white),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Asistente de evaluación',
                      style: TextStyle(color: Colors.white, fontSize: 18),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(
                'Sugerencias basadas en el prediagnóstico y en las calificaciones '
                'capturadas. Tú decides la calificación.',
                style: TextStyle(fontSize: 12, color: Colors.black54),
              ),
            ),
            Expanded(
              child: ListView.builder(
                controller: _scroll,
                padding: const EdgeInsets.all(12),
                itemCount: _mensajes.length + (_cargando ? 1 : 0),
                itemBuilder: (_, i) {
                  if (i == _mensajes.length) {
                    return const Padding(
                      padding: EdgeInsets.all(12),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          SizedBox(width: 10),
                          Text('Analizando la evaluación...'),
                        ],
                      ),
                    );
                  }
                  final m = _mensajes[i];
                  return Align(
                    alignment:
                        m.esUsuario
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                    child: Container(
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      padding: const EdgeInsets.all(12),
                      constraints: BoxConstraints(
                        maxWidth: MediaQuery.of(context).size.width * 0.85,
                      ),
                      decoration: BoxDecoration(
                        color: m.esUsuario ? _azul : const Color(0xFFEEF3F7),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: SelectableText(
                        m.texto,
                        style: TextStyle(
                          color: m.esUsuario ? Colors.white : Colors.black87,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                children: [
                  for (final s in _sugerencias)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: ActionChip(
                        label: Text(s, style: const TextStyle(fontSize: 12)),
                        onPressed: _cargando ? null : () => _enviar(s),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      minLines: 1,
                      maxLines: 3,
                      textInputAction: TextInputAction.send,
                      onSubmitted: _enviar,
                      decoration: const InputDecoration(
                        hintText: 'Pregunta al asistente...',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    style: IconButton.styleFrom(backgroundColor: _azul),
                    icon: const Icon(Icons.send),
                    onPressed: _cargando ? null : () => _enviar(_input.text),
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
