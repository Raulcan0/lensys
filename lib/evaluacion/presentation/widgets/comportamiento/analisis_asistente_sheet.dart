import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lensys/evaluacion/application/repositorios.dart';
import 'package:lensys/evaluacion/application/tabla_datos.dart';
import 'package:lensys/evaluacion/data/asistente_repository.dart';
import 'package:lensys/evaluacion/data/conexion.dart';

const _azul = Color(0xFF003056);

/// Calificaciones de la empresa que la app tiene en memoria, sin nombres de
/// personas (solo el id del asociado), en el formato que espera el asistente.
List<Map<String, dynamic>> calificacionesParaAsistente(WidgetRef ref) {
  final tabla = ref.read(tablaDatosProvider).tabla;
  return [
    for (final porEvaluacion in tabla.values)
      for (final filas in porEvaluacion.values)
        for (final f in filas)
          {
            'dimension_id': f['dimension_id']?.toString(),
            'principio': f['principio']?.toString(),
            'comportamiento': f['comportamiento']?.toString(),
            'cargo': f['cargo']?.toString(),
            'valor': f['valor'] is num ? (f['valor'] as num).toInt() : null,
            'observaciones': f['observaciones']?.toString(),
            'asociado_id': f['asociado_id']?.toString(),
          },
  ];
}

/// Muestra el análisis del asistente después de guardar una calificación:
/// dónde evaluar después y por qué. El consultor solo lo lee y sigue.
Future<void> mostrarAnalisisTrasGuardar(
  BuildContext context, {
  required String empresaId,
  required Map<String, dynamic> calificacionGuardada,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder:
        (_) => AnalisisAsistenteSheet(
          empresaId: empresaId,
          calificacionGuardada: calificacionGuardada,
        ),
  );
}

class AnalisisAsistenteSheet extends ConsumerStatefulWidget {
  const AnalisisAsistenteSheet({
    super.key,
    required this.empresaId,
    required this.calificacionGuardada,
  });

  final String empresaId;
  final Map<String, dynamic> calificacionGuardada;

  @override
  ConsumerState<AnalisisAsistenteSheet> createState() =>
      _AnalisisAsistenteSheetState();
}

class _AnalisisAsistenteSheetState
    extends ConsumerState<AnalisisAsistenteSheet> {
  static const _motivos = {
    'sin_evidencia': (
      'Sin evidencia de implementación',
      Icons.report_gmailerrorred,
      Color(0xFFC0392B),
    ),
    'falta_informacion': (
      'Falta información',
      Icons.help_outline,
      Color(0xFFB8860B),
    ),
    'contradiccion': (
      'Datos que no coinciden',
      Icons.compare_arrows,
      Color(0xFF7B1FA2),
    ),
    'cobertura': ('Falta evaluar', Icons.playlist_add_check, _azul),
  };
  static const _roles = {
    'ejecutivos': 'Ejecutivos',
    'gerentes': 'Gerentes',
    'miembros': 'Miembros',
  };

  AnalisisAsistente? _analisis;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _analisis = null;
      _error = null;
    });
    try {
      final a = await ref
          .read(asistenteRepositoryProvider)
          .analizar(
            empresaId: widget.empresaId,
            calificacionGuardada: widget.calificacionGuardada,
            calificaciones: calificacionesParaAsistente(ref),
          )
          .timeout(const Duration(seconds: 90));
      if (mounted) setState(() => _analisis = a);
    } on AsistenteException catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    } catch (e) {
      if (mounted) {
        setState(
          () =>
              _error =
                  esErrorDeConexion(e)
                      ? 'Sin conexión: la calificación quedó guardada. El '
                          'asistente analizará al recuperar internet.'
                      : 'No pude analizar la evaluación: $e',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.8,
      child: Column(
        children: [
          Container(
            color: _azul,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                const Icon(Icons.auto_awesome, color: Colors.white),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Calificación guardada · ¿Qué sigue?',
                    style: TextStyle(color: Colors.white, fontSize: 18),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, color: Colors.white),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          Expanded(child: _contenido()),
          Padding(
            padding: const EdgeInsets.all(12),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _azul,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                onPressed: () => Navigator.pop(context),
                child: const Text('Continuar evaluando'),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _contenido() {
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              TextButton.icon(
                icon: const Icon(Icons.refresh),
                label: const Text('Reintentar'),
                onPressed: _cargar,
              ),
            ],
          ),
        ),
      );
    }
    final a = _analisis;
    if (a == null) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 12),
            Text('El asistente está analizando la evaluación...'),
            SizedBox(height: 4),
            Text(
              'Puedes continuar; la calificación ya está guardada.',
              style: TextStyle(fontSize: 12, color: Colors.black54),
            ),
          ],
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Text(a.resumen, style: const TextStyle(fontSize: 14)),
        if (a.coberturaPorRol.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final e in a.coberturaPorRol.entries)
                Chip(
                  label: Text(
                    '${_roles[e.key] ?? e.key}: ${e.value}',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: 8),
        for (final (i, p) in a.prioridades.indexed) _tarjeta(i + 1, p),
      ],
    );
  }

  Widget _tarjeta(int n, PrioridadAsistente p) {
    final (etiqueta, icono, color) =
        _motivos[p.motivo] ?? ('Prioridad', Icons.flag, _azul);
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: color.withAlpha(120)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icono, color: color, size: 20),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '$n. ${p.comportamiento} · ${_roles[p.rol] ?? p.rol}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(etiqueta, style: TextStyle(color: color, fontSize: 12)),
            if (p.donde.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('Dónde: ${p.donde}'),
            ],
            const SizedBox(height: 4),
            Text('Por qué: ${p.razon}'),
            if (p.queHacer.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text('Qué preguntar u observar: ${p.queHacer}'),
            ],
            if (p.referencia.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'Referencia: ${p.referencia}',
                style: const TextStyle(fontSize: 12, color: Colors.black54),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
