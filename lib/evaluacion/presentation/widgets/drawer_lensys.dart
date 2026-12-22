// ignore_for_file: use_build_context_synchronously

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lensys/evaluacion/application/evaluacion_context.dart';
import 'package:lensys/evaluacion/application/repositorios.dart';
import 'package:lensys/evaluacion/application/tabla_datos.dart';
import 'package:lensys/evaluacion/domain/models/empresa.dart';
import 'package:lensys/evaluacion/domain/scoring_service.dart';
import 'package:lensys/evaluacion/application/text_size_provider.dart';
import 'package:lensys/evaluacion/presentation/screens/dashboard_screen.dart';
import 'package:lensys/evaluacion/presentation/screens/detalles_evaluacion.dart';
import 'package:lensys/evaluacion/presentation/screens/empresas_screen.dart';
import 'package:lensys/evaluacion/presentation/screens/historial_screen.dart';
import 'package:lensys/evaluacion/presentation/screens/tablas_screen.dart';
import 'package:lensys/auth/loader.dart';

/// 🧭 Drawer lateral Lensys
class DrawerLensys extends ConsumerWidget {
  const DrawerLensys({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final usuarios = ref.read(usuarioRepositoryProvider);
    final userEmail = usuarios.email ?? 'usuario@ejemplo.com';
    final textSize = ref.watch(textSizeProvider);
    final scale = textSize / 14.0;
    final contexto = ref.watch(evaluacionContextProvider);
    final empresa = contexto.empresaActual;

    return Drawer(
      child: Container(
        color: Theme.of(context).scaffoldBackgroundColor,
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            FutureBuilder<Map<String, dynamic>>(
              future: usuarios.obtenerNombreYFoto(),
              builder: (context, snapshot) {
                final nombre = snapshot.data?['nombre'] ?? 'Usuario';
                final fotoUrl = snapshot.data?['foto_url'];
                return UserAccountsDrawerHeader(
                  decoration: const BoxDecoration(color: Color(0xFF003056)),
                  accountName: Text(
                    nombre,
                    style: TextStyle(fontSize: 18 * scale, color: Colors.white),
                  ),
                  accountEmail: Text(
                    userEmail,
                    style: TextStyle(
                      fontSize: 14 * scale,
                      color: Colors.white.withOpacity(0.8),
                    ),
                  ),
                  currentAccountPicture:
                      (fotoUrl != null && fotoUrl.isNotEmpty)
                          ? CircleAvatar(
                            backgroundImage: NetworkImage(fotoUrl),
                            radius: 30 * scale,
                          )
                          : CircleAvatar(
                            backgroundColor: Colors.white,
                            radius: 30 * scale,
                            child: Icon(
                              Icons.person,
                              size: 40 * scale,
                              color: const Color(0xFF003056),
                            ),
                          ),
                );
              },
            ),

            // 🔹 Opciones del menú
            _item(
              context,
              icon: Icons.home,
              label: 'Inicio',
              scale: scale,
              onTap: () => _goTo(context, const EmpresasScreen(), reset: true),
            ),
            _item(
              context,
              icon: Icons.table_chart,
              label: 'Resultados',
              scale: scale,
              onTap: () {
                if (_noEmpresa(context, empresa)) return;
                _goTo(
                  context,
                  TablasDimensionScreen(
                    empresa: empresa!,
                    evaluacionId: empresa.id,
                    empresaId: empresa.id,
                    dimension: contexto.dimension,
                    asociadoId: contexto.asociadoId,
                  ),
                );
              },
            ),
            _item(
              context,
              icon: Icons.insert_chart,
              label: 'Detalle Evaluación',
              scale: scale,
              onTap: () {
                if (_noEmpresa(context, empresa)) return;
                final promediosPorDimension =
                    ScoringService.promediosParaDetalles(
                      ref.read(tablaDatosProvider).tabla,
                    );
                final dimensiones = promediosPorDimension.keys.toList();
                if (dimensiones.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        '⚠️ No hay datos para mostrar la evaluación.',
                      ),
                    ),
                  );
                  return;
                }

                final dimensionActual =
                    contexto.dimension.isNotEmpty &&
                            dimensiones.contains(contexto.dimension)
                        ? contexto.dimension
                        : dimensiones.first;
                final initialTabIndex = dimensiones.indexOf(dimensionActual);

                _goTo(
                  context,
                  DetallesEvaluacionScreen(
                    dimensionesPromedios: promediosPorDimension,
                    empresa: empresa!,
                    evaluacionId: empresa.id,
                    dimension: dimensionActual,
                    initialTabIndex: initialTabIndex < 0 ? 0 : initialTabIndex,
                    promedios: promediosPorDimension[dimensionActual],
                  ),
                );
              },
            ),
            _item(
              context,
              icon: Icons.dashboard,
              label: 'Dashboard',
              scale: scale,
              onTap: () {
                if (_noEmpresa(context, empresa)) return;
                _goTo(
                  context,
                  DashboardScreen(empresa: empresa!, evaluacionId: empresa.id),
                );
              },
            ),
            _item(
              context,
              icon: Icons.history,
              label: 'Historial',
              scale: scale,
              onTap: () => _goTo(context, const HistorialScreen()),
            ),
            const Divider(),

            // 🔴 Cerrar sesión
            _item(
              context,
              icon: Icons.logout,
              label: 'Cerrar sesión',
              iconColor: Colors.red,
              scale: scale,
              onTap: () async {
                await usuarios.cerrarSesion();
                _goTo(context, const LoaderScreen(), reset: true);
              },
            ),
          ],
        ),
      ),
    );
  }

  bool _noEmpresa(BuildContext context, Empresa? empresa) {
    if (empresa == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('⚠️ No hay empresa activa.')),
      );
      return true;
    }
    return false;
  }

  void _goTo(BuildContext context, Widget screen, {bool reset = false}) {
    final navigator = Navigator.of(context, rootNavigator: true);
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }

    if (reset) {
      navigator.pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => screen),
        (route) => false,
      );
    } else {
      navigator.push(MaterialPageRoute(builder: (_) => screen));
    }
  }

  ListTile _item(
    BuildContext context, {
    required IconData icon,
    required String label,
    required double scale,
    required VoidCallback onTap,
    Color? iconColor,
  }) {
    return ListTile(
      leading: Icon(icon, size: 24 * scale, color: iconColor ?? Colors.black87),
      title: Text(
        label,
        style: TextStyle(fontSize: 14 * scale, color: Colors.black87),
      ),
      onTap: onTap,
    );
  }
}
