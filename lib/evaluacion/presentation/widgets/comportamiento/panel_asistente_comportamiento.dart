import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lensys/evaluacion/application/repositorios.dart';
import 'package:lensys/evaluacion/data/asistente_repository.dart';
import 'package:lensys/evaluacion/data/conexion.dart';

const _azul = Color(0xFF003056);

/// Panel del asistente dentro de la pantalla de un comportamiento:
/// 1) al entrar muestra qué preguntar y qué evidencia pedir, según el
///    prediagnóstico de la empresa;
/// 2) con las notas del consultor propone una calificación y los hallazgos.
/// El consultor decide la calificación y qué hallazgos guardar.
class PanelAsistenteComportamiento extends ConsumerStatefulWidget {
  const PanelAsistenteComportamiento({
    super.key,
    required this.empresaId,
    required this.leerActual,
    required this.leerNotas,
    required this.onUsarCalificacion,
    required this.onHallazgosAceptados,
    required this.scaleFactor,
  });

  final String empresaId;

  /// Comportamiento, cargo, calificación y sistemas en pantalla.
  final Map<String, dynamic> Function() leerActual;

  /// Texto de las observaciones (notas del consultor).
  final String Function() leerNotas;
  final ValueChanged<int> onUsarCalificacion;
  final ValueChanged<List<HallazgoSugerido>> onHallazgosAceptados;
  final double scaleFactor;

  @override
  ConsumerState<PanelAsistenteComportamiento> createState() =>
      _PanelAsistenteComportamientoState();
}

class _PanelAsistenteComportamientoState
    extends ConsumerState<PanelAsistenteComportamiento> {
  static const _tipos = {
    'fortaleza': ('Fortaleza', Color(0xFF2E7D32)),
    'oportunidad': ('Oportunidad', Color(0xFFB8860B)),
    'brecha': ('Brecha', Color(0xFFC0392B)),
    'inconsistencia': ('Inconsistencia', Color(0xFF7B1FA2)),
  };

  GuiaAsistente? _guia;
  String? _errorGuia;
  bool _cargandoGuia = true;

  SugerenciaCalificacion? _sugerencia;
  String? _errorSugerencia;
  bool _analizando = false;
  final Set<int> _aceptados = {};

  @override
  void initState() {
    super.initState();
    _cargarGuia();
  }

  String _mensajeError(Object e) =>
      e is AsistenteException
          ? e.mensaje
          : esErrorDeConexion(e)
          ? 'Sin conexión: el asistente necesita internet. Puedes evaluar '
              'normalmente con la guía de la evaluación.'
          : 'El asistente no respondió: $e';

  Future<void> _cargarGuia() async {
    setState(() {
      _cargandoGuia = true;
      _errorGuia = null;
    });
    try {
      final g = await ref
          .read(asistenteRepositoryProvider)
          .guia(empresaId: widget.empresaId, actual: widget.leerActual())
          .timeout(const Duration(seconds: 90));
      if (mounted) setState(() => _guia = g);
    } catch (e) {
      if (mounted) setState(() => _errorGuia = _mensajeError(e));
    } finally {
      if (mounted) setState(() => _cargandoGuia = false);
    }
  }

  Future<void> _analizar() async {
    final notas = widget.leerNotas().trim();
    if (notas.length < 10) {
      setState(
        () =>
            _errorSugerencia =
                'Escribe primero tus notas: lo que observaste y lo que te '
                'respondieron.',
      );
      return;
    }
    setState(() {
      _analizando = true;
      _errorSugerencia = null;
    });
    try {
      final s = await ref
          .read(asistenteRepositoryProvider)
          .calificar(
            empresaId: widget.empresaId,
            actual: widget.leerActual(),
            notas: notas,
            guia: _guia,
          )
          .timeout(const Duration(seconds: 90));
      if (!mounted) return;
      setState(() {
        _sugerencia = s;
        _aceptados
          ..clear()
          ..addAll(List.generate(s.hallazgos.length, (i) => i));
      });
      _avisarHallazgos();
    } catch (e) {
      if (mounted) setState(() => _errorSugerencia = _mensajeError(e));
    } finally {
      if (mounted) setState(() => _analizando = false);
    }
  }

  void _avisarHallazgos() {
    final s = _sugerencia;
    widget.onHallazgosAceptados(
      s == null
          ? const []
          : [
            for (final (i, h) in s.hallazgos.indexed)
              if (_aceptados.contains(i)) h,
          ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.scaleFactor;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: _azul, width: 1),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.auto_awesome, color: _azul),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Asistente: qué evaluar aquí',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15 * f,
                      color: _azul,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ..._seccionGuia(f),
            const Divider(height: 24),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                icon:
                    _analizando
                        ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                        : const Icon(Icons.psychology_alt),
                label: Text(
                  _analizando
                      ? 'Analizando tus notas...'
                      : 'Analizar mis notas y sugerir calificación',
                ),
                onPressed: _analizando ? null : _analizar,
              ),
            ),
            if (_errorSugerencia != null) ...[
              const SizedBox(height: 6),
              Text(
                _errorSugerencia!,
                style: const TextStyle(color: Color(0xFFC0392B)),
              ),
            ],
            if (_sugerencia != null) ..._seccionSugerencia(_sugerencia!, f),
          ],
        ),
      ),
    );
  }

  List<Widget> _seccionGuia(double f) {
    if (_cargandoGuia) {
      return const [
        Row(
          children: [
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: 8),
            Text('Preparando la guía con el prediagnóstico...'),
          ],
        ),
      ];
    }
    if (_errorGuia != null) {
      return [
        Text(_errorGuia!),
        TextButton.icon(
          icon: const Icon(Icons.refresh),
          label: const Text('Reintentar'),
          onPressed: _cargarGuia,
        ),
      ];
    }
    final g = _guia!;
    final estilo = TextStyle(fontSize: 13.5 * f);
    final negrita = TextStyle(fontSize: 13.5 * f, fontWeight: FontWeight.bold);
    return [
      if (g.contextoPrevio.isNotEmpty)
        Text(
          g.contextoPrevio,
          style: TextStyle(fontSize: 12.5 * f, color: Colors.black54),
        ),
      const SizedBox(height: 6),
      for (final (i, p) in g.preguntas.indexed)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: '${i + 1}. ${p.texto}', style: estilo),
                if (p.referencia.isNotEmpty)
                  TextSpan(
                    text: '  (${p.referencia})',
                    style: TextStyle(fontSize: 11 * f, color: Colors.black45),
                  ),
              ],
            ),
          ),
        ),
      if (g.pide.isNotEmpty) ...[
        const SizedBox(height: 10),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(text: 'Pide: ', style: negrita),
              TextSpan(text: g.pide, style: estilo),
            ],
          ),
        ),
      ],
      if (g.escuchaVerde.isNotEmpty || g.escuchaRojo.isNotEmpty) ...[
        const SizedBox(height: 6),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(text: 'Escucha: ', style: negrita),
              if (g.escuchaVerde.isNotEmpty) ...[
                const TextSpan(text: '🟢 '),
                TextSpan(text: '${g.escuchaVerde}  ', style: estilo),
              ],
              if (g.escuchaRojo.isNotEmpty) ...[
                const TextSpan(text: '🔴 '),
                TextSpan(text: g.escuchaRojo, style: estilo),
              ],
            ],
          ),
        ),
      ],
      if (g.despuesSigue.isNotEmpty) ...[
        const SizedBox(height: 6),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(text: 'Después sigue: ', style: negrita),
              TextSpan(text: g.despuesSigue, style: estilo),
            ],
          ),
        ),
      ],
    ];
  }

  List<Widget> _seccionSugerencia(SugerenciaCalificacion s, double f) {
    return [
      const SizedBox(height: 12),
      Row(
        children: [
          Text(
            'Calificación sugerida: ${s.calificacion}',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 15 * f,
              color: _azul,
            ),
          ),
          const SizedBox(width: 8),
          Chip(
            label: Text(
              'Confianza ${s.confianza}',
              style: const TextStyle(fontSize: 11),
            ),
          ),
          const Spacer(),
          TextButton(
            onPressed: () => widget.onUsarCalificacion(s.calificacion),
            child: const Text('Usar'),
          ),
        ],
      ),
      Text(s.justificacion, style: TextStyle(fontSize: 13 * f)),
      for (final e in s.lentes.entries)
        Text(
          '• ${e.key[0].toUpperCase()}${e.key.substring(1)}: ${e.value}',
          style: TextStyle(fontSize: 12.5 * f),
        ),
      if (s.faltaInformacion.trim().isNotEmpty) ...[
        const SizedBox(height: 6),
        Text(
          'Falta información: ${s.faltaInformacion}',
          style: TextStyle(fontSize: 12.5 * f, color: const Color(0xFFB8860B)),
        ),
      ],
      if (s.hallazgos.isNotEmpty) ...[
        const SizedBox(height: 10),
        Text(
          'Hallazgos (se guardan los marcados)',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13 * f),
        ),
        for (final (i, h) in s.hallazgos.indexed)
          CheckboxListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: _aceptados.contains(i),
            onChanged: (v) {
              setState(
                () => v == true ? _aceptados.add(i) : _aceptados.remove(i),
              );
              _avisarHallazgos();
            },
            title: Text(
              '${_tipos[h.tipo]?.$1 ?? h.tipo}: ${h.titulo}',
              style: TextStyle(
                fontSize: 13 * f,
                fontWeight: FontWeight.w600,
                color: _tipos[h.tipo]?.$2,
              ),
            ),
            subtitle: Text(
              [
                h.descripcion,
                if (h.evidencia.isNotEmpty) 'Evidencia: ${h.evidencia}',
              ].join('\n'),
              style: TextStyle(fontSize: 12 * f),
            ),
          ),
      ],
    ];
  }
}
