import 'package:flutter/material.dart';
import 'package:lensys/custom/appcolors.dart';
import 'package:lensys/evaluacion/services/evaluacion_cache_service.dart';
import 'package:lensys/evaluacion/widgets/drawer_lensys.dart'; // para acceder a EvaluacionContext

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
          final empresaId = EvaluacionContext.empresaActual?.id;

          if (empresaId == null || empresaId.isEmpty) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('⚠️ No hay empresa activa para sincronizar')),
            );
            return;
          }

          try {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('🔄 Sincronizando todo el módulo...')),
            );

            final cache = EvaluacionCacheService();
            await cache.syncEvaluacionPorEmpresa(empresaId);
            await DimensionesSyncService.syncTodasDimensiones(empresaId);

            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('✅ Sincronización completada correctamente')),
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
