import 'package:flutter/material.dart';
import 'package:lensys/lmes/models/opcion_multiple.dart';

class OpcionMultipleDropdown extends StatefulWidget {
  final OpcionMultiple? initialValue;
  final ValueChanged<OpcionMultiple> onChanged;

  const OpcionMultipleDropdown({
    super.key,
    this.initialValue,
    required this.onChanged,
  });

  @override
  State<OpcionMultipleDropdown> createState() => _OpcionMultipleDropdownState();
}

class _OpcionMultipleDropdownState extends State<OpcionMultipleDropdown> {
  OpcionMultiple? _selected;

  String _descripcion(OpcionMultiple opcion) {
    switch (opcion.etiqueta) {
      case 'A+':
        return 'Referencia de clase mundial';
      case 'A':
        return 'Sostenible con buenos resultados';
      case 'B':
        return 'Definitivamente yendo en la dirección correcta';
      case 'C':
        return 'Algunas lagunas en el proceso, pero buscando mejorar';
      case 'D':
        return 'Área clara de mejora';
      case 'F':
      default:
        return 'No se ha documentado ni se ha seguido ningún proceso';
    }
  }

  @override
  void initState() {
    super.initState();
    _selected = widget.initialValue;
  }

  @override
  void didUpdateWidget(covariant OpcionMultipleDropdown oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialValue != widget.initialValue) {
      _selected = widget.initialValue;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButtonFormField<OpcionMultiple>(
          value: _selected,
          decoration: const InputDecoration(
            labelText: 'Selecciona calificación',
            border: OutlineInputBorder(),
          ),
          hint: const Text('-- Selecciona --'), // 👈 inicia en blanco
          items:
              OpcionMultiple.valores.map((opcion) {
                final texto = '${opcion.etiqueta} - ${_descripcion(opcion)}';
                return DropdownMenuItem<OpcionMultiple>(
                  value: opcion,
                  child: Text(
                    texto,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                );
              }).toList(),
          onChanged: (value) {
            if (value == null) return;
            setState(() {
              _selected = value;
            });
            widget.onChanged(value);
          },
        ),
        const SizedBox(height: 8),
        if (_selected != null)
          Text(
            '${_selected!.etiqueta}: ${_descripcion(_selected!)}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
      ],
    );
  }
}
