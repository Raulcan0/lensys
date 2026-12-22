import 'dart:io';
import 'dart:typed_data';

import 'package:lensys/evaluacion/data/cache_local.dart';
import 'package:lensys/evaluacion/data/cola_sincronizacion.dart';
import 'package:lensys/evaluacion/data/conexion.dart';
import 'package:lensys/evaluacion/domain/models/calificacion.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

/// Evidencia elegida para una calificación: subida (url) o guardada en el
/// dispositivo para subirla al volver la conexión (rutaLocal).
typedef EvidenciaGuardada = ({String? url, String? rutaLocal});

/// Acceso a la tabla `calificaciones`, preparado para trabajar sin conexión:
/// - Lecturas: del servidor, guardando una copia; sin conexión, la copia.
/// - Escrituras: al servidor; sin conexión, a la [ColaSincronizacion].
/// En ambos casos se suman los cambios pendientes de la cola.
class CalificacionRepository {
  CalificacionRepository({
    SupabaseClient? client,
    ColaSincronizacion? cola,
    CacheLocal? cache,
  }) : _clientOverride = client,
       _cola = cola ?? ColaSincronizacion(),
       _cache = cache ?? CacheLocal();

  final SupabaseClient? _clientOverride;
  final ColaSincronizacion _cola;
  final CacheLocal _cache;

  static const _tabla = 'calificaciones';
  static const _bucketEvidencias = 'evidencias';

  SupabaseClient get _client => _clientOverride ?? Supabase.instance.client;

  static String _claveAsociado(String id) => 'calificaciones_asociado_$id';
  static String _claveEmpresa(String id) => 'calificaciones_empresa_$id';

  // ---------------------------------------------------------------------
  // Lecturas
  // ---------------------------------------------------------------------

  /// Lee del servidor y guarda la copia; sin conexión devuelve la copia.
  Future<List<Map<String, dynamic>>> _leer(
    String claveCache,
    Future<List<Map<String, dynamic>>> Function() remoto,
  ) async {
    try {
      final filas = await remoto().timeout(tiempoMaximoServidor);
      await _cache.guardarLista(claveCache, filas);
      return filas;
    } catch (e) {
      if (!esErrorDeConexion(e)) rethrow;
      return _cache.leerLista(claveCache);
    }
  }

  /// Agrega (o reemplaza por `id`) las calificaciones pendientes de subir
  /// que cumplen [filtro].
  Future<List<Map<String, dynamic>>> _conPendientes(
    List<Map<String, dynamic>> filas,
    bool Function(Map<String, dynamic>) filtro,
  ) async {
    final pendientes = [
      for (final p in await _cola.calificaciones())
        if (filtro(p)) ColaSincronizacion.limpia(p),
    ];
    if (pendientes.isEmpty) return filas;
    final ids = {for (final p in pendientes) p['id']};
    return [...filas.where((f) => !ids.contains(f['id'])), ...pendientes];
  }

  Future<List<Calificacion>> getCalificacionesPorAsociado(
    String idAsociado,
  ) async {
    List<Map<String, dynamic>> filas;
    try {
      filas = List<Map<String, dynamic>>.from(
        await _client
            .from(_tabla)
            .select()
            .eq('id_asociado', idAsociado)
            .timeout(tiempoMaximoServidor),
      );
      await _cache.guardarLista(_claveAsociado(idAsociado), filas);
    } catch (e) {
      if (!esErrorDeConexion(e)) rethrow;
      // Sin conexión: copia del asociado más las copias de las empresas
      // (por si este asociado no se abrió antes con conexión).
      final porId = <Object?, Map<String, dynamic>>{};
      for (final f in [
        ...await _cache.leerConPrefijo('calificaciones_empresa_'),
        ...await _cache.leerLista(_claveAsociado(idAsociado)),
      ]) {
        if (f['id_asociado'] == idAsociado) porId[f['id']] = f;
      }
      filas = porId.values.toList();
    }
    final todas = await _conPendientes(
      filas,
      (p) => p['id_asociado'] == idAsociado,
    );
    return todas.map(Calificacion.fromMap).toList();
  }

  /// Calificación del asociado para ese comportamiento, empresa y dimensión.
  Future<Calificacion?> getCalificacionExistente({
    required String idAsociado,
    required String idEmpresa,
    required int idDimension,
    required String comportamiento,
  }) async {
    for (final c in await getCalificacionesPorAsociado(idAsociado)) {
      if (c.idEmpresa == idEmpresa &&
          c.idDimension == idDimension &&
          c.comportamiento == comportamiento) {
        return c;
      }
    }
    return null;
  }

  /// Todas las filas de calificaciones de una empresa (crudas), incluidas
  /// las pendientes de subir.
  Future<List<Map<String, dynamic>>> obtenerFilasPorEmpresa(
    String empresaId,
  ) async {
    final filas = await _leer(
      _claveEmpresa(empresaId),
      () async => List<Map<String, dynamic>>.from(
        await _client.from(_tabla).select().eq('id_empresa', empresaId),
      ),
    );
    return _conPendientes(filas, (p) => p['id_empresa'] == empresaId);
  }

  /// Calificaciones de la empresa en una dimensión (de un asociado, si se
  /// indica). Funciona sin conexión con la copia local.
  Future<int> contar({
    required String empresaId,
    required String dimensionId,
    String? asociadoId,
  }) async {
    final dim = int.tryParse(dimensionId) ?? -1;
    final filas = await obtenerFilasPorEmpresa(empresaId);
    return filas
        .where(
          (f) =>
              int.tryParse('${f['id_dimension']}') == dim &&
              (asociadoId == null || f['id_asociado'] == asociadoId),
        )
        .length;
  }

  /// Stream realtime de las calificaciones de una empresa.
  Stream<List<Map<String, dynamic>>> streamPorEmpresa(String empresaId) {
    return _client
        .from(_tabla)
        .stream(primaryKey: ['id'])
        .eq('id_empresa', empresaId);
  }

  // ---------------------------------------------------------------------
  // Escrituras
  // ---------------------------------------------------------------------

  /// Sube la imagen de evidencia. Sin conexión la guarda en el dispositivo
  /// para subirla junto con la calificación más tarde.
  Future<EvidenciaGuardada> guardarEvidencia(Uint8List bytes) async {
    try {
      return (url: await _subirEvidencia(bytes), rutaLocal: null);
    } catch (e) {
      if (!esErrorDeConexion(e)) rethrow;
      final dir = Directory(
        '${(await getApplicationDocumentsDirectory()).path}/evidencias_pendientes',
      );
      await dir.create(recursive: true);
      final archivo = File('${dir.path}/${const Uuid().v4()}.jpg');
      await archivo.writeAsBytes(bytes);
      return (url: null, rutaLocal: archivo.path);
    }
  }

  Future<String> _subirEvidencia(Uint8List bytes) async {
    final nombre = const Uuid().v4();
    await _client.storage
        .from(_bucketEvidencias)
        .uploadBinary(
          nombre,
          bytes,
          fileOptions: const FileOptions(contentType: 'image/jpeg'),
        )
        .timeout(tiempoMaximoServidor);
    return _client.storage.from(_bucketEvidencias).getPublicUrl(nombre);
  }

  /// Guarda (inserta o actualiza por `id`) la calificación.
  ///
  /// Devuelve true si quedó en el servidor y false si se guardó en el
  /// dispositivo para subirla después. Lanza el error si el servidor la
  /// rechazó (permisos, datos inválidos).
  Future<bool> guardar(Calificacion c, {String? evidenciaLocal}) async {
    if (c.id.isEmpty || c.idAsociado.isEmpty || c.idEmpresa.isEmpty) {
      throw ArgumentError('Calificación incompleta (id, asociado o empresa).');
    }
    if (c.idDimension == 0) throw ArgumentError('ID de dimensión vacío');

    final fila = c.toMap();
    // Si se edita una calificación que seguía pendiente con evidencia sin
    // subir, se conserva esa evidencia.
    evidenciaLocal ??= await _evidenciaPendiente(c.id);
    try {
      await _subir(fila, evidenciaLocal);
      await _cola.quitarCalificacion(c.id);
      return true;
    } catch (e) {
      if (!esErrorDeConexion(e)) rethrow;
      await _cola.ponerCalificacion({
        ...fila,
        if (evidenciaLocal != null)
          ColaSincronizacion.evidenciaLocal: evidenciaLocal,
      });
      return false;
    }
  }

  Future<String?> _evidenciaPendiente(String id) async {
    for (final p in await _cola.calificaciones()) {
      if (p['id'] == id) return p[ColaSincronizacion.evidenciaLocal] as String?;
    }
    return null;
  }

  /// Sube la evidencia pendiente (si hay) y hace upsert de la fila. Al
  /// terminar actualiza las copias locales.
  Future<void> _subir(Map<String, dynamic> fila, String? evidenciaLocal) async {
    final datos = ColaSincronizacion.limpia(fila);
    if (evidenciaLocal != null) {
      final archivo = File(evidenciaLocal);
      if (await archivo.exists()) {
        datos['evidencia_url'] = await _subirEvidencia(
          await archivo.readAsBytes(),
        );
      }
    }
    await _client
        .from(_tabla)
        .upsert(datos, onConflict: 'id')
        .timeout(tiempoMaximoServidor);
    if (evidenciaLocal != null) {
      try {
        await File(evidenciaLocal).delete();
      } catch (_) {}
    }
    await _actualizarCopias(datos);
  }

  Future<void> _actualizarCopias(Map<String, dynamic> fila) async {
    for (final clave in [
      _claveAsociado('${fila['id_asociado']}'),
      _claveEmpresa('${fila['id_empresa']}'),
    ]) {
      final filas = await _cache.leerLista(clave)
        ..removeWhere((f) => f['id'] == fila['id'])
        ..add(fila);
      await _cache.guardarLista(clave, filas);
    }
  }

  /// Sube las calificaciones pendientes. Se detiene si no hay conexión.
  /// Devuelve cuántas se subieron.
  Future<int> subirPendientes() async {
    var subidas = 0;
    for (final p in await _cola.calificaciones()) {
      final id = '${p['id']}';
      try {
        await _subir(p, p[ColaSincronizacion.evidenciaLocal] as String?);
        await _cola.quitarCalificacion(id);
        subidas++;
      } catch (e) {
        if (esErrorDeConexion(e)) break;
        await _cola.errorCalificacion(id, e.toString());
      }
    }
    return subidas;
  }
}
