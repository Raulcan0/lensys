import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lensys/evaluacion/application/repositorios.dart';

/// Nombres del catálogo de sistemas asociados (tabla `sistemas_asociados`),
/// ordenados como en la lista de selección. Es la misma lista para el botón
/// "Sistemas asociados" y para el gráfico de sistemas; se invalida al
/// agregar, editar o eliminar un sistema.
final sistemasCatalogoProvider = FutureProvider<List<String>>((ref) async {
  final filas = await ref.read(sistemasAsociadosRepositoryProvider).listar();
  final nombres = [
    for (final f in filas)
      if ((f['nombre']?.toString().trim() ?? '').isNotEmpty)
        f['nombre'].toString().trim(),
  ]..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  return nombres;
});
