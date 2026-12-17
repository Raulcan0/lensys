import 'package:flutter/material.dart';
import 'package:lensys/lmes/models/empresa.dart';
import 'package:lensys/lmes/models/evaluacion.dart';
import 'package:lensys/lmes/models/preguntas.dart';
import 'package:lensys/lmes/services/calculadorlmes.dart';
import 'package:lensys/lmes/services/lmes_service.dart';
import 'package:lensys/lmes/screens/preguntasscreen.dart';

class MenuNuevaEvaluacionScreen extends StatefulWidget {
  final Empresa empresa;

  const MenuNuevaEvaluacionScreen({super.key, required this.empresa});

  @override
  State<MenuNuevaEvaluacionScreen> createState() =>
      _MenuNuevaEvaluacionScreenState();
}

class _MenuNuevaEvaluacionScreenState extends State<MenuNuevaEvaluacionScreen> {
  late Future<List<Tema>> _futureTemas;
  late Future<List<Evaluacion>> _futureEvaluaciones;
  final LmesCrudService _crudService = LmesCrudService();

  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _futureTemas = TemaProvider.cargarTemas();
    _futureEvaluaciones = _crudService.getEvaluaciones(widget.empresa.id);
  }

  void _recargar() {
    setState(() {
      _futureTemas = TemaProvider.cargarTemas(forceReload: true);
      _futureEvaluaciones = _crudService.getEvaluaciones(widget.empresa.id);
    });
  }

  Future<void> _iniciarEvaluacion(
    List<Tema> temas, {
    bool forzarNueva = false,
  }) async {
    if (_loading) return;

    setState(() => _loading = true);

    try {
      String evaluacionId;

      if (forzarNueva) {
        evaluacionId = await _crudService.crearEvaluacion(widget.empresa.id);
      } else {
        final evaluaciones = await _crudService.getEvaluaciones(
          widget.empresa.id,
        );
        if (evaluaciones.isNotEmpty) {
          evaluacionId = evaluaciones.first.id;
        } else {
          evaluacionId = await _crudService.crearEvaluacion(widget.empresa.id);
        }
      }

      if (!mounted) return;

      Navigator.of(context).push(
        MaterialPageRoute(
          builder:
              (_) => PreguntasScreen(
                temas: temas,
                empresa: widget.empresa,
                evaluacionId: evaluacionId,
              ),
        ),
      );

      setState(() {
        _futureEvaluaciones = _crudService.getEvaluaciones(widget.empresa.id);
      });
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error al iniciar evaluación:\n$e'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final service = LmesService();

    return Scaffold(
      appBar: AppBar(title: const Text('Evaluación LMES'), centerTitle: true),
      body: FutureBuilder<List<Tema>>(
        future: _futureTemas,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            return Center(
              child: ElevatedButton(
                onPressed: _recargar,
                child: const Text('Reintentar'),
              ),
            );
          }

          final temas = snapshot.data ?? [];

          if (temas.isEmpty) {
            return const Center(child: Text('No hay temas disponibles'));
          }

          final conteo = {for (final s in LmesService.ordenSecciones) s: 0};

          for (final t in temas) {
            final s = service.normalizarSeccion(t.seccion);
            conteo[s] = (conteo[s] ?? 0) + 1;
          }

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              ...LmesService.ordenSecciones.map((s) {
                return Card(
                  child: ListTile(
                    title: Text(s),
                    subtitle: Text('${conteo[s] ?? 0} preguntas'),
                  ),
                );
              }),
              const SizedBox(height: 20),
              FutureBuilder<List<Evaluacion>>(
                future: _futureEvaluaciones,
                builder: (context, evalSnapshot) {
                  final evaluaciones =
                      evalSnapshot.data ?? const <Evaluacion>[];
                  final tieneEvaluaciones = evaluaciones.isNotEmpty;

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (tieneEvaluaciones)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            'Ya existe una evaluación para esta empresa. Puedes continuarla o crear otra.',
                            style: TextStyle(
                              color:
                                  Theme.of(
                                    context,
                                  ).colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed:
                              _loading
                                  ? null
                                  : () => _iniciarEvaluacion(
                                    temas,
                                    forzarNueva: false,
                                  ),
                          child:
                              _loading
                                  ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                  : Text(
                                    tieneEvaluaciones
                                        ? 'Continuar evaluación'
                                        : 'Iniciar evaluación',
                                  ),
                        ),
                      ),
                      if (tieneEvaluaciones) ...[
                        const SizedBox(height: 10),
                        OutlinedButton(
                          onPressed:
                              _loading
                                  ? null
                                  : () => _iniciarEvaluacion(
                                    temas,
                                    forzarNueva: true,
                                  ),
                          child: const Text('Nueva evaluación'),
                        ),
                      ],
                    ],
                  );
                },
              ),
            ],
          );
        },
      ),
    );
  }
}
