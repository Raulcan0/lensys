import 'package:flutter/material.dart';

/// Lista de sistemas elegidos como chips que se pueden quitar.
class SistemasSeleccionados extends StatelessWidget {
  const SistemasSeleccionados({
    super.key,
    required this.sistemas,
    required this.scaleFactor,
    required this.onQuitar,
  });

  final List<String> sistemas;
  final double scaleFactor;
  final ValueChanged<String> onQuitar;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        Text(
          'Sistemas Asociados:',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 14 * scaleFactor,
          ),
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8.0,
          runSpacing: 4.0,
          children:
              sistemas
                  .map(
                    (s) => Chip(
                      label: Text(
                        s,
                        style: TextStyle(fontSize: 12 * scaleFactor),
                      ),
                      onDeleted: () => onQuitar(s),
                    ),
                  )
                  .toList(),
        ),
      ],
    );
  }
}
