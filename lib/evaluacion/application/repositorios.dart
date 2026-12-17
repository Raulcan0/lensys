import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lensys/evaluacion/data/asociado_repository.dart';
import 'package:lensys/evaluacion/data/calificacion_repository.dart';
import 'package:lensys/evaluacion/data/chat_repository.dart';
import 'package:lensys/evaluacion/data/dashboard_repository.dart';
import 'package:lensys/evaluacion/data/empresa_repository.dart';
import 'package:lensys/evaluacion/data/evaluacion_cache_repository.dart';
import 'package:lensys/evaluacion/data/evaluacion_repository.dart';
import 'package:lensys/evaluacion/data/shingo_repository.dart';
import 'package:lensys/evaluacion/data/sistemas_asociados_repository.dart';
import 'package:lensys/evaluacion/data/storage_repository.dart';
import 'package:lensys/evaluacion/data/usuario_repository.dart';

/// Un provider por repositorio: es el único punto donde se crean.
final empresaRepositoryProvider = Provider<EmpresaRepository>(
  (ref) => EmpresaRepository(),
);
final asociadoRepositoryProvider = Provider<AsociadoRepository>(
  (ref) => AsociadoRepository(),
);
final evaluacionRepositoryProvider = Provider<EvaluacionRepository>(
  (ref) => EvaluacionRepository(),
);
final calificacionRepositoryProvider = Provider<CalificacionRepository>(
  (ref) => CalificacionRepository(),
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
