import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lensys/evaluacion/application/sincronizacion.dart';

/// Icono de la barra superior con los cambios pendientes de subir. Al
/// tocarlo intenta sincronizar.
class IndicadorSincronizacion extends ConsumerWidget {
  const IndicadorSincronizacion({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final estado = ref.watch(sincronizacionProvider);

    if (estado.sincronizando) {
      return const Padding(
        padding: EdgeInsets.all(14),
        child: SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
        ),
      );
    }

    final pendientes = estado.pendientes;
    return IconButton(
      tooltip:
          pendientes == 0
              ? 'Todo sincronizado'
              : '$pendientes cambio(s) sin subir. Toca para sincronizar.',
      icon: Badge(
        isLabelVisible: pendientes > 0,
        label: Text('$pendientes'),
        child: Icon(
          pendientes == 0 ? Icons.cloud_done_outlined : Icons.cloud_upload,
          color: Colors.white,
        ),
      ),
      onPressed: () async {
        final messenger = ScaffoldMessenger.of(context);
        final subidos =
            await ref.read(sincronizacionProvider.notifier).sincronizar();
        final restantes = ref.read(sincronizacionProvider).pendientes;
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              restantes == 0
                  ? (subidos == 0
                      ? 'Todo está sincronizado.'
                      : 'Se subieron $subidos cambio(s). Todo sincronizado.')
                  : 'Quedan $restantes cambio(s) sin subir '
                      '(sin conexión o rechazados por el servidor).',
            ),
          ),
        );
      },
    );
  }
}
