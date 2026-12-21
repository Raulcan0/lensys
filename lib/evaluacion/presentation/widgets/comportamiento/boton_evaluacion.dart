import 'package:flutter/material.dart';

/// Botón azul con icono que usa la pantalla de evaluación de comportamiento.
class BotonEvaluacion extends StatelessWidget {
  const BotonEvaluacion({
    super.key,
    required this.icono,
    required this.texto,
    required this.scaleFactor,
    required this.onPressed,
  });

  final IconData icono;
  final String texto;
  final double scaleFactor;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return ElevatedButton.icon(
      icon: Icon(icono),
      label: Text(texto, style: TextStyle(fontSize: 14 * scaleFactor)),
      onPressed: onPressed,
      style: ElevatedButton.styleFrom(
        backgroundColor: const Color(0xFF003056),
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8.0)),
        padding: EdgeInsets.symmetric(
          vertical: 12 * scaleFactor,
          horizontal: 16 * scaleFactor,
        ),
      ),
    );
  }
}
