import 'package:flutter/material.dart';
import 'package:lensys/evaluacion/domain/models/shingo_result_data.dart';

/// Tarjeta de una categoría de resultados Shingo con sus subcategorías.
class CategoriaShingoCard extends StatelessWidget {
  const CategoriaShingoCard({
    super.key,
    required this.categoria,
    required this.hoja,
    required this.onEditar,
    required this.onAgregarSubcategoria,
    required this.onEliminarSubcategoria,
    required this.onEliminarCategoria,
  });

  final String categoria;
  final ShingoResultData hoja;

  /// Recibe null para la categoría o el nombre de la subcategoría.
  final void Function(String? subcategoria) onEditar;
  final VoidCallback onAgregarSubcategoria;
  final ValueChanged<String> onEliminarSubcategoria;
  final VoidCallback onEliminarCategoria;

  @override
  Widget build(BuildContext context) {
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
                  child: Text(
                    categoria.toUpperCase(),
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ),
                Text(
                  'Calificación: ${hoja.calificacion}',
                  style: const TextStyle(fontSize: 14),
                ),
                IconButton(
                  icon: const Icon(Icons.edit, color: Colors.blue),
                  tooltip: 'Editar categoría',
                  onPressed: () => onEditar(null),
                ),
              ],
            ),
            if (hoja.subcategorias.isNotEmpty) ...[
              const SizedBox(height: 6),
              ...hoja.subcategorias.entries.map(
                (entry) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const SizedBox(width: 24),
                        Expanded(
                          child: Text(
                            entry.key,
                            style: const TextStyle(fontSize: 15),
                          ),
                        ),
                        Text(
                          'Calificación: ${entry.value.calificacion}',
                          style: const TextStyle(fontSize: 14),
                        ),
                        IconButton(
                          icon: const Icon(Icons.edit, color: Colors.blue),
                          tooltip: 'Editar subcategoría',
                          onPressed: () => onEditar(entry.key),
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete, color: Colors.red),
                          tooltip: 'Eliminar subcategoría',
                          onPressed: () => onEliminarSubcategoria(entry.key),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                  ],
                ),
              ),
            ],
            Row(
              children: [
                const Icon(Icons.add, color: Colors.green),
                TextButton(
                  onPressed: onAgregarSubcategoria,
                  child: const Text('Agregar subcategoría'),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.delete, color: Colors.red),
                  tooltip: 'Eliminar categoría',
                  onPressed: onEliminarCategoria,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
