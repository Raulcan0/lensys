import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lensys/evaluacion/data/asistente_repository.dart';
import 'package:lensys/evaluacion/data/prediagnostico_repository.dart';
import 'package:lensys/evaluacion/data/asociado_repository.dart';
import 'package:lensys/evaluacion/data/calificacion_repository.dart';
import 'package:lensys/evaluacion/data/chat_repository.dart';
import 'package:lensys/evaluacion/data/cola_sincronizacion.dart';
import 'package:lensys/evaluacion/data/dashboard_repository.dart';
import 'package:lensys/evaluacion/data/empresa_repository.dart';
import 'package:lensys/evaluacion/data/evaluacion_cache_repository.dart';
import 'package:lensys/evaluacion/data/evaluacion_repository.dart';
import 'package:lensys/evaluacion/data/shingo_repository.dart';
import 'package:lensys/evaluacion/data/sistemas_asociados_repository.dart';
import 'package:lensys/evaluacion/data/storage_repository.dart';
import 'package:lensys/evaluacion/data/usuario_repository.dart';

/// Un provider por repositorio: es el único punto donde se crean.
final asistenteRepositoryProvider = Provider<AsistenteRepository>(
  (ref) => AsistenteRepository(),
);
final prediagnosticoRepositoryProvider = Provider<PrediagnosticoRepository>(
  (ref) => PrediagnosticoRepository(),
);
final empresaRepositoryProvider = Provider<EmpresaRepository>(
  (ref) => EmpresaRepository(),
);
/// Cambios hechos sin conexión pendientes de subir (una sola cola).
final colaSincronizacionProvider = Provider<ColaSincronizacion>(
  (ref) => ColaSincronizacion(),
);
final asociadoRepositoryProvider = Provider<AsociadoRepository>(
  (ref) => AsociadoRepository(
    cola: ref.read(colaSincronizacionProvider),
    calificaciones: ref.read(calificacionRepositoryProvider),
  ),
);
final evaluacionRepositoryProvider = Provider<EvaluacionRepository>(
  (ref) => EvaluacionRepository(
    calificaciones: ref.read(calificacionRepositoryProvider),
  ),
);
final calificacionRepositoryProvider = Provider<CalificacionRepository>(
  (ref) => CalificacionRepository(cola: ref.read(colaSincronizacionProvider)),
);
final dashboardRepositoryProvider = Provider<DashboardRepository>(
  (ref) => DashboardRepository(),
);
final shingoRepositoryProvider = Provider<ShingoRepository>(
  (ref) => ShingoRepository(),
);
final usuarioRepositoryProvider = Provider<UsuarioRepository>(
  (ref) => UsuarioRepository(),
);
final storageRepositoryProvider = Provider<StorageRepository>(
  (ref) => StorageRepository(),
);
final chatRepositoryProvider = Provider<ChatRepository>(
  (ref) => ChatRepository(),
);
final sistemasAsociadosRepositoryProvider =
    Provider<SistemasAsociadosRepository>(
      (ref) => SistemasAsociadosRepository(),
    );
final evaluacionCacheProvider = Provider<EvaluacionCacheService>(
  (ref) => EvaluacionCacheService(ref.read(calificacionRepositoryProvider)),
);
