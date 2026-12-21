// ignore_for_file: use_build_context_synchronously

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lensys/evaluacion/domain/models/empresa.dart';
import 'package:lensys/evaluacion/domain/models/shingo_result_data.dart';
import 'package:lensys/evaluacion/domain/shingo_catalogo.dart';
export 'package:lensys/evaluacion/domain/models/shingo_result_data.dart';
import 'package:lensys/evaluacion/application/shingo_resultados.dart';
import 'package:lensys/evaluacion/widgets/shingo_hojas.dart';
import 'package:lensys/evaluacion/services/shingoservice.dart';
 
class ShingoCategorias extends ConsumerStatefulWidget {
  final Empresa? empresa;
  final String? evaluacionId;

  const ShingoCategorias({super.key, this.empresa, this.evaluacionId});

  @override
  ConsumerState<ShingoCategorias> createState() => _ShingoCategoriasState();
}

class _ShingoCategoriasState extends ConsumerState<ShingoCategorias> {
  List<String> categorias = [...ShingoCatalogo.categoriasResultados];

  Map<String, ShingoResultData> get _tabla => ref.read(shingoProvider).tabla;
  ShingoNotifier get _shingo => ref.read(shingoProvider.notifier);

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    await _shingo.cargar();
    if (mounted) setState(() {});
  }

  void abrirHoja(String categoria, {String? subcategoria}) async {
    final parent = _tabla.putIfAbsent(categoria, () => ShingoResultData());
    final data = subcategoria == null
        ? parent
        : parent.subcategorias.putIfAbsent(subcategoria, () => ShingoResultData());

    // Abrimos la pantalla de edición y esperamos un posible resultado devuelto
    // (idealmente HojaShingoWidget hace `Navigator.pop(context, updatedData)` al guardar).
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => HojaShingoWidget(
          titulo: subcategoria ?? categoria,
          data: data,
          empresaNombre: widget.empresa?.nombre,
          evaluacionId: widget.evaluacionId,
        ),
      ),
    );

    // Si la pantalla de edición devolvió una instancia actualizada, úsala.
    if (result is ShingoResultData) {
      if (subcategoria == null) {
        _tabla[categoria] = result;
      } else {
        _tabla[categoria]!.subcategorias[subcategoria] = result;
      }
    }

    // Guardar en cache (persistencia local) y recargar desde cache para asegurar consistencia
    await _shingo.guardar();
    await _shingo.cargar();

    if (!mounted) return;
    setState(() {});
  }

  void agregarCategoria() async {
    final controller = TextEditingController();
    final nombre = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Nueva categoría'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Nombre de la categoría'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.pop(context, controller.text), child: const Text('Agregar')),
        ],
      ),
    );
    if (nombre != null && nombre.trim().isNotEmpty) {
      setState(() {
        categorias.add(nombre.trim());
        _tabla.putIfAbsent(nombre.trim(), () => ShingoResultData());
      });
      await _shingo.guardar();
    }
  }

  void eliminarCategoria(String categoria) async {
    setState(() {
      categorias.remove(categoria);
      _tabla.remove(categoria);
    });
    await _shingo.guardar();
  }

  void agregarSubcategoria(String categoria) async {
    final controller = TextEditingController();
    final nombre = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Nueva subcategoría'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Nombre de la subcategoría'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.pop(context, controller.text), child: const Text('Agregar')),
        ],
      ),
    );
    if (nombre != null && nombre.trim().isNotEmpty) {
      setState(() {
        final hoja = _tabla.putIfAbsent(categoria, () => ShingoResultData());
        hoja.subcategorias.putIfAbsent(nombre.trim(), () => ShingoResultData());
      });
      await _shingo.guardar();
    }
  }

  void eliminarSubcategoria(String categoria, String subcategoria) async {
    setState(() {
      _tabla[categoria]?.subcategorias.remove(subcategoria);
    });
    await _shingo.guardar();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(shingoProvider);
    final empresaNombre = widget.empresa?.nombre ?? '';

    return Scaffold(
      appBar: AppBar(
        title: const Text('EVALUACION DE RESULTADOS'),
        actions: [
          IconButton(
            icon: const Icon(Icons.picture_as_pdf),
            tooltip: 'Generar reporte Shingo',
            onPressed: () async {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Generando reporte Shingo...')),
              );
              try {
                final eid = widget.empresa?.id;
                final evalId = widget.evaluacionId;
                if (eid == null || eid.trim().isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('No se puede generar el reporte: falta el ID de la empresa.')),
                  );
                  return;
                }

                await ReporteShingoService.generarYRegistrarShingoPdf(
                  tabla: _tabla,
                  evaluacionId: evalId ?? 'unknown',
                  empresaId: eid,
                  empresaNombre: empresaNombre.isNotEmpty ? empresaNombre : 'Empresa',
                );
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Reporte Shingo generado y subido correctamente.')),
                );
              } catch (e) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Error al generar el reporte: $e')),
                );
              }
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: agregarCategoria,
        tooltip: 'Agregar categoría',
        child: const Icon(Icons.add),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.all(20),
                itemCount: categorias.length,
                itemBuilder: (context, index) {
                  final cat = categorias[index];
                  final hoja = _tabla.putIfAbsent(cat, () => ShingoResultData());
                  return Card(
                    margin: const EdgeInsets.symmetric(vertical: 10),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(cat.toUpperCase(), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                              ),
                              Text('Calificación: ${hoja.calificacion}', style: const TextStyle(fontSize: 14)),
                              IconButton(
                                icon: const Icon(Icons.edit, color: Colors.blue),
                                tooltip: 'Editar categoría',
                                onPressed: () => abrirHoja(cat),
                              ),
                            ],
                          ),
                          if (hoja.subcategorias.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            ...hoja.subcategorias.entries.map((entry) => Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        const SizedBox(width: 24),
                                        Expanded(
                                          child: Text(entry.key, style: const TextStyle(fontSize: 15)),
                                        ),
                                        Text('Calificación: ${entry.value.calificacion}', style: const TextStyle(fontSize: 14)),
                                        IconButton(
                                          icon: const Icon(Icons.edit, color: Colors.blue),
                                          tooltip: 'Editar subcategoría',
                                          onPressed: () => abrirHoja(cat, subcategoria: entry.key),
                                        ),
                                        IconButton(
                                          icon: const Icon(Icons.delete, color: Colors.red),
                                          tooltip: 'Eliminar subcategoría',
                                          onPressed: () => eliminarSubcategoria(cat, entry.key),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                  ],
                                )),
                          ],
                          Row(
                            children: [
                              const Icon(Icons.add, color: Colors.green),
                              TextButton(
                                onPressed: () => agregarSubcategoria(cat),
                                child: const Text('Agregar subcategoría'),
                              ),
                              const Spacer(),
                              IconButton(
                                icon: const Icon(Icons.delete, color: Colors.red),
                                tooltip: 'Eliminar categoría',
                                onPressed: () => eliminarCategoria(cat),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
