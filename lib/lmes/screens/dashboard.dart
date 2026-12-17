import 'package:flutter/material.dart';

class LmesDashboard extends StatelessWidget {
  const LmesDashboard({super.key});

  static const List<_LmesSeccion> _secciones = [
    _LmesSeccion(
      titulo: 'Sistemas de Administración',
      posibles: 20,
      temas: [
        _LmesTema(1, 'Despliegue de Políticas'),
        _LmesTema(2, 'Sistema de Gestión'),
        _LmesTema(3, 'Trabajo Estándar del Líder'),
        _LmesTema(4, 'Mejora Continua'),
      ],
    ),
    _LmesSeccion(
      titulo: 'Liderazgo Centrado en las Personas',
      posibles: 25,
      temas: [
        _LmesTema(5, 'Respeto a los Miembros del Equipo'),
        _LmesTema(6, 'Moral'),
        _LmesTema(7, 'Solución de Problemas'),
        _LmesTema(8, 'Desarrollo del Personal'),
        _LmesTema(9, 'Reconocimiento y Recompensa'),
      ],
    ),
    _LmesSeccion(
      titulo: 'Seguridad, Salud y Ambiental',
      posibles: 15,
      temas: [
        _LmesTema(10, 'Seguridad'),
        _LmesTema(11, 'Energía'),
        _LmesTema(12, 'Huella de Carbón'),
      ],
    ),
    _LmesSeccion(
      titulo: 'Mejora de Operaciones',
      posibles: 85,
      temas: [
        _LmesTema(13, 'Identificación y Eliminación de Desperdicios'),
        _LmesTema(14, 'Entrega Puntual'),
        _LmesTema(15, 'Calidad'),
        _LmesTema(16, 'Materia Prima'),
        _LmesTema(17, 'Producto Terminado'),
        _LmesTema(18, 'Manejo de Materiales'),
        _LmesTema(19, 'Trabajo Estándar'),
        _LmesTema(20, 'Sistema de Jalón'),
        _LmesTema(21, 'Sincronización'),
        _LmesTema(22, 'Carga Nivelada'),
        _LmesTema(23, 'Programas de Mantenimiento'),
        _LmesTema(24, 'Administración Visual'),
        _LmesTema(25, 'Analísis de Flujo de Valor'),
        _LmesTema(26, '5S'),
        _LmesTema(27, 'Cambios de Modelo'),
        _LmesTema(28, 'Distribución de Lay Out para Flujo'),
        _LmesTema(29, 'Entrenamiento Cruzado'),
      ],
    ),
    _LmesSeccion(
      titulo: 'Areas de Soporte a Operaciones (en la Oficina)',
      posibles: 55,
      temas: [
        _LmesTema(30, 'Reducción de Desperdicios'),
        _LmesTema(31, 'Nivel de Servicio'),
        _LmesTema(32, 'Calidad'),
        _LmesTema(33, 'Información Sincronizada'),
        _LmesTema(34, 'Carga Nivelada'),
        _LmesTema(35, 'Trabajo Estándar'),
        _LmesTema(36, 'Administración Visual'),
        _LmesTema(37, 'Análisis del Flujo de Valor'),
        _LmesTema(38, '5S'),
        _LmesTema(39, 'Distribución del Flujo'),
        _LmesTema(40, 'Entrenamiento Cruzado'),
      ],
    ),
    _LmesSeccion(
      titulo: 'Desarrollo de Productos',
      posibles: 15,
      temas: [
        _LmesTema(41, 'Diseño Interno'),
        _LmesTema(42, 'Diseño Externo'),
        _LmesTema(43, 'Diseño de Herramientas'),
      ],
    ),
    _LmesSeccion(
      titulo: 'Desarrollo de Proveedores y Abastecimientos',
      posibles: 15,
      temas: [
        _LmesTema(44, 'Proveedores'),
        _LmesTema(45, 'Mejora de Proveedores'),
        _LmesTema(46, 'Sistemas Basados en Jalón'),
      ],
    ),
    _LmesSeccion(
      titulo: 'Calidad',
      posibles: 20,
      temas: [
        _LmesTema(47, 'Scrap'),
        _LmesTema(48, 'Lealtad de Clientes'),
        _LmesTema(49, 'Resultados de Calidad'),
        _LmesTema(50, 'Garantías'),
      ],
    ),
    _LmesSeccion(
      titulo: 'Costos',
      posibles: 15,
      temas: [
        _LmesTema(51, 'Valor Agregado por Empleado'),
        _LmesTema(52, 'Rotación de Inventario'),
        _LmesTema(53, 'Administración de las Capacidades'),
      ],
    ),
    _LmesSeccion(
      titulo: 'Entregas',
      posibles: 20,
      temas: [
        _LmesTema(54, 'Entregas Completas y a Tiempo'),
        _LmesTema(55, 'Tiempo para Procesar y Entregar'),
        _LmesTema(56, 'Fletes Especiales'),
        _LmesTema(57, 'Embarques Pendientes'),
      ],
    ),
    _LmesSeccion(
      titulo: 'Rentabilidad',
      posibles: 15,
      temas: [
        _LmesTema(58, 'EBIT'),
        _LmesTema(59, 'Utilidad de Operación'),
        _LmesTema(60, 'Participación de Mercado'),
      ],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final totalPosibles = _secciones.fold<int>(
      0,
      (sum, seccion) => sum + seccion.posibles,
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Dashboard LMES'), centerTitle: true),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Secciones y Sub Categorías',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 16),
            Container(
              decoration: BoxDecoration(
                border: Border.all(color: Colors.black, width: 1),
                color: Colors.white,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _HeaderRow(),
                  for (final seccion in _secciones) ...[
                    _SectionRow(seccion: seccion),
                    for (final tema in seccion.temas) _ThemeRow(tema: tema),
                  ],
                  const _TotalSpacer(),
                  _TotalRow(totalPosibles: totalPosibles),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeaderRow extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Colors.black, width: 1)),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 4,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
              child: Text(
                'Secciones y Sub Categorías',
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
          ),
          Container(
            width: 86,
            decoration: const BoxDecoration(
              border: Border(left: BorderSide(color: Colors.black, width: 1)),
            ),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 10, vertical: 12),
              child: Text(
                'Posibles',
                textAlign: TextAlign.right,
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionRow extends StatelessWidget {
  final _LmesSeccion seccion;

  const _SectionRow({required this.seccion});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFD9F8FB),
        border: Border.all(color: Colors.black, width: 1),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 4,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              child: Text(
                seccion.titulo,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                ),
              ),
            ),
          ),
          Container(
            width: 86,
            decoration: const BoxDecoration(
              border: Border(left: BorderSide(color: Colors.black, width: 1)),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              child: Text(
                seccion.posibles.toString(),
                textAlign: TextAlign.right,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ThemeRow extends StatelessWidget {
  final _LmesTema tema;

  const _ThemeRow({required this.tema});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Colors.black, width: 1)),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 4,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              child: Row(
                children: [
                  SizedBox(
                    width: 28,
                    child: Text(
                      tema.id.toString(),
                      textAlign: TextAlign.right,
                      style: const TextStyle(fontSize: 14),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      tema.titulo,
                      style: const TextStyle(fontSize: 14),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Container(
            width: 86,
            decoration: const BoxDecoration(
              border: Border(left: BorderSide(color: Colors.black, width: 1)),
            ),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              child: Text(
                '5',
                textAlign: TextAlign.right,
                style: TextStyle(fontSize: 14),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TotalSpacer extends StatelessWidget {
  const _TotalSpacer();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(height: 4);
  }
}

class _TotalRow extends StatelessWidget {
  final int totalPosibles;

  const _TotalRow({required this.totalPosibles});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFD9F8FB),
        border: Border.all(color: Colors.black, width: 1),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 4,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
              child: Text(
                'Total',
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
          ),
          Container(
            width: 86,
            decoration: const BoxDecoration(
              border: Border(left: BorderSide(color: Colors.black, width: 1)),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
              child: Text(
                totalPosibles.toString(),
                textAlign: TextAlign.right,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                  color: Colors.red,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LmesSeccion {
  final String titulo;
  final int posibles;
  final List<_LmesTema> temas;

  const _LmesSeccion({
    required this.titulo,
    required this.posibles,
    required this.temas,
  });
}

class _LmesTema {
  final int id;
  final String titulo;

  const _LmesTema(this.id, this.titulo);
}
