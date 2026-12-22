import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lensys/evaluacion/application/repositorios.dart';
import 'package:lensys/evaluacion/data/prediagnostico_repository.dart';
import 'package:lensys/evaluacion/domain/models/empresa.dart';
import 'package:lensys/evaluacion/presentation/screens/prereporte_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _azul = Color(0xFF003056);

/// Al crear la evaluación: se suben los documentos que entregó la empresa
/// (prereporte, resultados, principios, reportes de sistemas...) y la IA
/// arma el prereporte con el método Shingo.
class DocumentosEvaluacionScreen extends ConsumerStatefulWidget {
  const DocumentosEvaluacionScreen({super.key, required this.empresa});

  final Empresa empresa;

  @override
  ConsumerState<DocumentosEvaluacionScreen> createState() =>
      _DocumentosEvaluacionScreenState();
}

class _DocumentosEvaluacionScreenState
    extends ConsumerState<DocumentosEvaluacionScreen> {
  List<FileObject> _documentos = [];
  EstadoPrediagnostico _estado = EstadoPrediagnostico.pendiente;
  bool _cargando = true;
  bool _subiendo = false;

  /// true mientras esta pantalla está corriendo los pasos del análisis.
  bool _corriendo = false;

  PrediagnosticoRepository get _repo =>
      ref.read(prediagnosticoRepositoryProvider);

  @override
  void initState() {
    super.initState();
    _recargar();
  }

  Future<void> _recargar() async {
    try {
      final docs = await _repo.documentos(widget.empresa.id);
      final est = await _repo.estado(widget.empresa.id);
      if (!mounted) return;
      setState(() {
        _documentos = docs;
        _estado = est;
        _cargando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _cargando = false);
      _mensaje('No se pudieron leer los documentos: $e');
    }
  }

  void _mensaje(String t) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
    }
  }

  Future<void> _agregar() async {
    final r = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      type: FileType.custom,
      allowedExtensions: PrediagnosticoRepository.extensionesPermitidas,
      withData: true,
    );
    if (r == null) return;
    setState(() => _subiendo = true);
    var subidos = 0;
    for (final f in r.files) {
      final bytes = f.bytes;
      if (bytes == null) continue;
      try {
        await _repo.subir(widget.empresa.id, f.name, bytes);
        subidos++;
      } catch (e) {
        _mensaje('No se pudo subir ${f.name}: $e');
      }
    }
    if (!mounted) return;
    setState(() => _subiendo = false);
    _mensaje('$subidos documento(s) subidos');
    _recargar();
  }

  Future<void> _borrar(FileObject f) async {
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: const Text('Quitar documento'),
            content: Text('¿Quitar ${f.name} de la evaluación?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancelar'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Quitar'),
              ),
            ],
          ),
    );
    if (ok != true) return;
    try {
      await _repo.borrar(widget.empresa.id, f.name);
      _recargar();
    } catch (e) {
      _mensaje('No se pudo quitar: $e');
    }
  }

  /// Corre el análisis por pasos cortos desde la app: cada paso es una
  /// llamada al servidor. Si se interrumpe, "Continuar" retoma lo pendiente.
  Future<void> _analizar({bool reiniciar = false}) async {
    if (_corriendo) return;
    setState(() {
      _corriendo = true;
      _estado = const EstadoPrediagnostico(
        estado: 'analizando',
        progreso: 'Preparando el análisis',
      );
    });
    try {
      final r = await _repo.iniciar(
        widget.empresa.id,
        widget.empresa.nombre,
        reiniciar: reiniciar,
      );
      final plan = r.plan;
      final hechos = {...r.hechos};
      void avance(String etiqueta) {
        if (!mounted) return;
        setState(
          () =>
              _estado = EstadoPrediagnostico(
                estado: 'analizando',
                progreso: '$etiqueta (${hechos.length} de ${plan.length})',
                documentos: _estado.documentos,
              ),
        );
      }

      int k(Map<String, dynamic> p) => (p['k'] as num).toInt();
      // 1) Documentos y comportamientos: de 3 en 3.
      final porDocumento = [
        for (final p in plan)
          if ((p['tipo'] == 'doc' || p['tipo'] == 'comp') &&
              !hechos.contains(k(p)))
            p,
      ];
      var siguiente = 0;
      Future<void> trabajador() async {
        while (mounted && siguiente < porDocumento.length) {
          final p = porDocumento[siguiente++];
          avance('${p['etiqueta']}');
          await _repo.paso(widget.empresa.id, widget.empresa.nombre, k(p));
          hechos.add(k(p));
          avance('${p['etiqueta']}');
        }
      }

      await Future.wait([for (var i = 0; i < 3; i++) trabajador()]);
      if (!mounted) return;
      // 2) Síntesis, guía y cálculo: en orden.
      for (final p in plan) {
        if (p['tipo'] == 'doc' ||
            p['tipo'] == 'comp' ||
            hechos.contains(k(p))) {
          continue;
        }
        avance('${p['etiqueta']}');
        await _repo.paso(widget.empresa.id, widget.empresa.nombre, k(p));
        hechos.add(k(p));
      }
      await _recargar();
    } catch (e) {
      _mensaje('El análisis se detuvo: $e. Puedes continuarlo.');
      await _recargar();
    } finally {
      if (mounted) setState(() => _corriendo = false);
    }
  }

  void _verPrereporte() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PrereporteScreen(empresa: widget.empresa),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: _azul,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Text(
          'Documentos · ${widget.empresa.nombre}',
          style: const TextStyle(color: Colors.white),
        ),
      ),
      body:
          _cargando
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const Text(
                    'Sube los documentos que entregó la empresa: solicitud de '
                    'información respondida, reporte de sistemas y '
                    'comportamientos, resultados (Excel), principios, informes. '
                    'La IA los analiza con el método Shingo y arma el '
                    'prereporte. Formatos: PDF, Word, PowerPoint, Excel, '
                    'imágenes.',
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          icon:
                              _subiendo
                                  ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                  : const Icon(Icons.upload_file),
                          label: Text(
                            _subiendo ? 'Subiendo...' : 'Agregar documentos',
                          ),
                          onPressed: _subiendo || _corriendo ? null : _agregar,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (_documentos.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(12),
                      child: Text('Todavía no hay documentos.'),
                    ),
                  for (final f in _documentos)
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.description, color: _azul),
                        title: Text(f.name),
                        subtitle: Text(_leido(f.name)),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline),
                          onPressed: _corriendo ? null : () => _borrar(f),
                        ),
                      ),
                    ),
                  const SizedBox(height: 16),
                  _tarjetaEstado(),
                ],
              ),
    );
  }

  /// Cómo leyó la IA el documento en el último análisis.
  String _leido(String nombre) {
    for (final d in _estado.documentos) {
      if (d['nombre'] == nombre) return 'Analizado: ${d['leido']}';
    }
    return 'Sin analizar';
  }

  Widget _tarjetaEstado() {
    final e = _estado;
    final hayDocs = _documentos.isNotEmpty;
    return Card(
      color: const Color(0xFFEEF3F7),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              switch (e.estado) {
                'analizando' => 'La IA está analizando los documentos',
                'listo' => 'Prereporte listo',
                'error' => 'El análisis no terminó',
                _ => 'Prereporte pendiente',
              },
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 6),
            if (e.analizando && !_corriendo)
              const Text(
                'El análisis quedó a medias. Toca "Continuar análisis" para '
                'terminarlo sin repetir lo que ya se hizo.',
              ),
            if (_corriendo) ...[
              Text(e.progreso ?? ''),
              const SizedBox(height: 8),
              const LinearProgressIndicator(),
              const SizedBox(height: 6),
              const Text(
                'Puede tardar unos minutos. Mantén esta pantalla abierta; si '
                'sales, el análisis se pausa y luego puedes continuarlo.',
                style: TextStyle(fontSize: 12, color: Colors.black54),
              ),
            ],
            if (e.estado == 'error') Text(e.error ?? 'Error desconocido'),
            if (e.listo)
              Text(
                'Pre-score documental: '
                '${(e.resultado!['prescore'] as Map?)?['total'] ?? '-'} / 1,000',
              ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _azul,
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.auto_awesome),
                  label: Text(
                    e.listo || e.estado == 'error'
                        ? 'Volver a analizar'
                        : 'Analizar con IA',
                  ),
                  onPressed:
                      hayDocs && !_corriendo
                          ? () => _analizar(reiniciar: true)
                          : null,
                ),
                // Un análisis que quedó a medias (se cerró la app o falló un
                // paso) se continúa sin repetir lo ya hecho.
                if (!_corriendo && (e.analizando || e.estado == 'error'))
                  OutlinedButton.icon(
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('Continuar análisis'),
                    onPressed: _analizar,
                  ),
                if (e.listo)
                  OutlinedButton.icon(
                    icon: const Icon(Icons.assessment),
                    label: const Text('Ver prereporte'),
                    onPressed: _verPrereporte,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
