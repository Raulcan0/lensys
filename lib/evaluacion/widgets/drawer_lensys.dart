// ignore_for_file: use_build_context_synchronously

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:lensys/evaluacion/domain/models/empresa.dart';
import 'package:lensys/evaluacion/domain/scoring_service.dart';
import 'package:lensys/evaluacion/providers/text_size_provider.dart';
import 'package:lensys/evaluacion/screens/dashboard_screen.dart';
import 'package:lensys/evaluacion/screens/detalles_evaluacion.dart';
import 'package:lensys/evaluacion/screens/empresas_screen.dart';
import 'package:lensys/evaluacion/screens/historial_screen.dart';
import 'package:lensys/evaluacion/screens/tablas_screen.dart';
import 'package:lensys/evaluacion/services/evaluacion_cache_service.dart';
import 'package:lensys/auth/loader.dart';
import 'package:lensys/custom/appcolors.dart';

/// 🌐 Contexto global de evaluación (empresa, asociado, dimensión actual)
class EvaluacionContext {
  static Empresa? empresaActual;
  static String asociadoId = '';
  static String dimension = '';
}

/// 🧭 Drawer lateral Lensys
class DrawerLensys extends ConsumerWidget {
  const DrawerLensys({super.key});

  Future<Map<String, dynamic>> _getUserData() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return {'nombre': 'Usuario', 'foto_url': null};

    final data =
        await Supabase.instance.client
            .from('usuarios')
            .select('nombre, foto_url')
            .eq('id', user.id)
            .maybeSingle();

    return {
      'nombre': data?['nombre'] ?? 'Usuario',
      'foto_url': data?['foto_url'],
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = Supabase.instance.client.auth.currentUser;
    final userEmail = user?.email ?? 'usuario@ejemplo.com';
    final textSize = ref.watch(textSizeProvider);
    final scale = textSize / 14.0;
    final empresa = EvaluacionContext.empresaActual;

    return Drawer(
      child: Container(
        color: Theme.of(context).scaffoldBackgroundColor,
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            FutureBuilder<Map<String, dynamic>>(
              future: _getUserData(),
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
                    dimension: EvaluacionContext.dimension,
                    asociadoId: EvaluacionContext.asociadoId,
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
                  TablasDimensionScreen.tablaDatos,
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
                    EvaluacionContext.dimension.isNotEmpty &&
                            dimensiones.contains(EvaluacionContext.dimension)
                        ? EvaluacionContext.dimension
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
                await Supabase.instance.client.auth.signOut();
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

/// 🔄 FAB global para sincronizar todo el módulo actual
class GlobalFloatingMenu extends StatelessWidget {
  const GlobalFloatingMenu({super.key});

  @override
  Widget build(BuildContext context) {
    return Positioned(
      bottom: 20,
      left: 20,
      child: FloatingActionButton(
        heroTag: 'sync',
        backgroundColor: AppColors.d3,
        child: const Icon(Icons.sync, color: Colors.white),
        onPressed: () async {
          final empresa = EvaluacionContext.empresaActual;

          if (empresa == null || empresa.id.isEmpty) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('⚠️ No hay empresa activa para sincronizar'),
              ),
            );
            return;
          }

          try {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('🔄 Sincronizando todo el módulo...'),
              ),
            );

            final cache = EvaluacionCacheService();
            await cache.syncEvaluacionPorEmpresa(empresa.id);
            await DimensionesSyncService.syncTodasDimensiones(empresa.id);

            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('✅ Sincronización completada: ${empresa.nombre}'),
              ),
            );
          } catch (e) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('⚠️ Error al sincronizar: $e'),
                backgroundColor: Colors.red,
              ),
            );
          }
        },
      ),
    );
  }
}
