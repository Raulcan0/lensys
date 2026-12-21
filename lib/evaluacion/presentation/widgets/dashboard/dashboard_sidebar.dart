import 'package:flutter/material.dart';

/// Barra lateral derecha del dashboard: leyenda de niveles, botón de chat y
/// menú de reportes ('word' | 'pdf' | 'excel').
class DashboardSidebar extends StatelessWidget {
  const DashboardSidebar({
    super.key,
    required this.onAbrirChat,
    required this.onGenerarReporte,
  });

  final VoidCallback onAbrirChat;
  final Future<void> Function(String formato) onGenerarReporte;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 56,
      color: const Color.fromARGB(255, 3, 51, 90),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(height: 18),
          const _LeyendaNivel(
            tooltip: 'Ejecutivo',
            etiqueta: 'Ejecutivo',
            color: Colors.orange,
          ),
          const SizedBox(height: 18),
          const _LeyendaNivel(
            tooltip: 'Gerente',
            etiqueta: 'Gerente',
            color: Colors.green,
          ),
          const SizedBox(height: 18),
          const _LeyendaNivel(
            tooltip: 'Miembro de equipo',
            etiqueta: 'Miembro de equipo',
            color: Colors.blue,
          ),
          const SizedBox(height: 26),
          IconButton(
            icon: const Icon(Icons.chat, color: Colors.white),
            onPressed: onAbrirChat,
            tooltip: 'Chat Interno',
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.file_present, color: Colors.amber),
            tooltip: 'Generar Reporte',
            itemBuilder:
                (context) => const [
                  PopupMenuItem(
                    value: 'word',
                    child: _OpcionReporte(
                      icono: Icons.description,
                      color: Colors.blue,
                      texto: 'Reporte Word',
                    ),
                  ),
                  PopupMenuItem(
                    value: 'pdf',
                    child: _OpcionReporte(
                      icono: Icons.picture_as_pdf,
                      color: Colors.red,
                      texto: 'Reporte PDF',
                    ),
                  ),
                  PopupMenuItem(
                    value: 'excel',
                    child: _OpcionReporte(
                      icono: Icons.table_chart,
                      color: Colors.green,
                      texto: 'Reporte Excel',
                    ),
                  ),
                ],
            onSelected: onGenerarReporte,
          ),
        ],
      ),
    );
  }
}

class _LeyendaNivel extends StatelessWidget {
  const _LeyendaNivel({
    required this.tooltip,
    required this.etiqueta,
    required this.color,
  });

  final String tooltip;
  final String etiqueta;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Column(
        children: [
          Icon(Icons.help_outline, color: color, size: 32),
          const SizedBox(height: 4),
          Text(
            etiqueta,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.bold,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }
}

class _OpcionReporte extends StatelessWidget {
  const _OpcionReporte({
    required this.icono,
    required this.color,
    required this.texto,
  });

  final IconData icono;
  final Color color;
  final String texto;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icono, color: color),
        const SizedBox(width: 8),
        Text(texto),
      ],
    );
  }
}
