// ignore_for_file: unused_element

import 'dart:io';
import 'dart:typed_data';

import 'package:lensys/evaluacion/domain/models/asociado.dart';
import 'package:lensys/evaluacion/domain/models/calificacion.dart';
import 'package:lensys/evaluacion/domain/models/empresa.dart';
import 'package:lensys/evaluacion/domain/models/evaluacion.dart';
import 'package:lensys/evaluacion/domain/scoring_service.dart';
import 'package:lensys/evaluacion/screens/tablas_screen.dart';
import 'package:lensys/evaluacion/services/calap.dart';
import 'package:lensys/evaluacion/services/evaluacion_cache_service.dart';

// Añadir importación
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

class SupabaseService {
  final SupabaseClient _client = Supabase.instance.client;

  // AUTH
  Future<Map<String, dynamic>> register(
    String email,
    String password,
    String telefono,
  ) async {
    try {
      await _client.auth.signUp(
        email: email,
        password: password,
        data: {'telefono': telefono},
      );
      return {'success': true};
    } on AuthException catch (e) {
      return {'success': false, 'message': e.message};
    } catch (e) {
      return {'success': false, 'message': 'Error desconocido: $e'};
    }
  }

  Future<bool> login(String email, String password) async {
    try {
      await _client.auth.signInWithPassword(email: email, password: password);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> resetPassword(String email) async {
    try {
      await _client.auth.resetPasswordForEmail(email);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> signOut() async {
    await _client.auth.signOut();
  }

  String? get userId => _client.auth.currentUser?.id;

  // EMPRESAS
  Future<List<Empresa>> getEmpresas() async {
    try {
      final response = await _client.from('empresas').select();
      return response.map((e) => Empresa.fromMap(e)).toList();
    } catch (e) {
      return [];
    }
  }

  Future<void> addEmpresa(Empresa empresa) async {
    await _client.from('empresas').insert(empresa.toMap());
  }

  Future<void> updateEmpresa(String id, Empresa empresa) async {
    await _client.from('empresas').update(empresa.toMap()).eq('id', id);
  }

  Future<void> deleteEmpresa(String id) async {
    await _client.from('empresas').delete().eq('id', id);
  }

  // ASOCIADOS
  Future<List<Asociado>> getAsociadosPorEmpresa(String empresaId) async {
    final response = await _client
        .from('asociados')
        .select()
        .eq('empresa_id', empresaId);
    return (response as List).map((e) => Asociado.fromMap(e)).toList();
  }

  Future<void> addAsociado(Asociado asociado) async {
    await _client.from('asociados').insert(asociado.toMap());
  }

  Future<void> updateAsociado(String id, Asociado asociado) async {
    await _client.from('asociados').update(asociado.toMap()).eq('id', id);
  }

  Future<void> deleteAsociado(String id) async {
    await _client.from('asociados').delete().eq('id', id);
  }

  // EVALUACIONES
  Future<List<Evaluacion>> getEvaluaciones() async {
    final response = await _client.from('evaluaciones').select();
    return (response as List)
        .map((e) => Evaluacion.fromMap(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<Evaluacion> addEvaluacion(Evaluacion evaluacion) async {
    if (evaluacion.id.isEmpty ||
        evaluacion.empresaId.isEmpty ||
        evaluacion.asociadoId.isEmpty) {
      throw Exception('Todos los IDs son obligatorios');
    }

    final data =
        await _client
            .from('evaluaciones')
            .insert(evaluacion.toMap())
            .select()
            .single();

    return Evaluacion.fromMap(Map<String, dynamic>.from(data));
  }

  Future<void> updateEvaluacion(String id, Evaluacion evaluacion) async {
    await _client.from('evaluaciones').update(evaluacion.toMap()).eq('id', id);
  }

  Future<void> deleteEvaluacion(String id) async {
    await _client.from('evaluaciones').delete().eq('id', id);
  }

  // CALIFICACIONES
  Future<List<Calificacion>> getCalificacionesPorAsociado(
    String idAsociado,
  ) async {
    final response = await _client
        .from('calificaciones')
        .select()
        .eq('id_asociado', idAsociado);
    return (response as List).map((e) => Calificacion.fromMap(e)).toList();
  }

  Future<void> addCalificacion(
    Calificacion calificacion, {
    required String id,
    required String idAsociado,
  }) async {
    try {
      // Verificación más detallada
      if (calificacion.id.isEmpty) {
        throw Exception("ID de calificación vacío");
      }
      if (calificacion.idAsociado.isEmpty) {
        throw Exception("ID de asociado vacío");
      }
      if (calificacion.idEmpresa.isEmpty) {
        throw Exception("ID de empresa vacío");
      }
      if (calificacion.idDimension == 0) {
        throw Exception("ID de dimensión vacío");
      }

      ("Intentando guardar calificación:");
      ("ID: ${calificacion.id}");
      ("ID Asociado: ${calificacion.idAsociado}");
      ("ID Empresa: ${calificacion.idEmpresa}");
      ("ID Dimensión: ${calificacion.idDimension}");

      // Si todo está correcto, intentar guardar
      await _client.from('calificaciones').insert(calificacion.toMap());
      ("✅ Calificación guardada con éxito");
    } catch (e) {
      ("❌ Error al guardar calificación: $e");
      rethrow; // Re-lanzar para manejar arriba
    }
  }

  Future<void> updateCalificacion(String id, int nuevoPuntaje) async {
    await _client
        .from('calificaciones')
        .update({'puntaje': nuevoPuntaje})
        .eq('id', id);
  }

  Future<void> deleteCalificacion(String id) async {
    await _client.from('calificaciones').delete().eq('id', id);
  }

  Future<List<Calificacion>> getAllCalificaciones() async {
    final response = await _client.from('calificaciones').select();
    return (response as List).map((e) => Calificacion.fromMap(e)).toList();
  }

  Future<void> updateCalificacionFull(Calificacion calificacion) async {
    try {
      final dataToUpdate = {
        'puntaje': calificacion.puntaje,
        'observaciones': calificacion.observaciones,
        'sistemas': calificacion.sistemas,
        'evidencia_url': calificacion.evidenciaUrl,
        'fecha_evaluacion': calificacion.fechaEvaluacion.toIso8601String(),
      };

      await _client
          .from('calificaciones')
          .update(dataToUpdate)
          .eq('id', calificacion.id);

      ("✅ Calificación actualizada correctamente: ${calificacion.id}");
      ("Observaciones: ${calificacion.observaciones}");
    } catch (e) {
      ("❌ Error al actualizar calificación completa: $e");
      rethrow;
    }
  }

  /// Obtiene todas las calificaciones de una empresa
  Future<List<Map<String, dynamic>>> getCalificacionesPorEmpresa(
    String empresaId,
  ) async {
    if (empresaId.isEmpty) return [];
    const String selectColumns =
        'id, id_asociado, id_empresa, id_dimension, comportamiento, puntaje, fecha_evaluacion, observaciones, sistemas, evidencia_url';
    final res = await Supabase.instance.client
        .from('calificaciones')
        .select(selectColumns)
        .eq('id_empresa', empresaId)
        .order('fecha_evaluacion', ascending: true);
    return List<Map<String, dynamic>>.from(res as List);
  }

  // DASHBOARD
  Future<List<Map<String, dynamic>>> getResultadosDashboard({
    String? empresaId,
    int? dimensionId,
  }) async {
    final query = _client.from('resultados_dashboard').select();
    if (empresaId != null) query.eq('empresa_id', empresaId);
    if (dimensionId != null) query.eq('dimension', dimensionId);

    final response = await query;
    return (response as List).map((e) {
      return {
        'titulo': e['dimension'] ?? 'Sin título',
        'promedio': e['promedio_general'] ?? 0.0,
      };
    }).toList();
  }

  Future<void> subirResultadosDashboard(
    List<Map<String, dynamic>> resultados,
  ) async {
    if (resultados.isEmpty) return;

    final inserciones =
        resultados.map((resultado) {
          return {
            'id': const Uuid().v4(),
            'dimension': resultado['dimension'],
            'promedio_ejecutivo': resultado['promedio_ejecutivo'],
            'promedio_gerente': resultado['promedio_gerente'],
            'promedio_miembro': resultado['promedio_miembro'],
            'promedio_general': resultado['promedio_general'],
            'fecha': resultado['fecha'],
            'empresa_id': resultado['empresa_id'] ?? '',
          };
        }).toList();

    await _client.from('resultados_dashboard').insert(inserciones);
  }

  Future<void> subirDetallesComportamiento(
    List<Map<String, dynamic>> detalles,
  ) async {
    if (detalles.isEmpty) return;
    await _client.from('detalles_comportamiento').insert(detalles);
  }

  // PERFIL
  Future<Map<String, dynamic>?> getPerfil() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return null;

    final response =
        await _client.from('usuarios').select().eq('id', user.id).single();
    return response;
  }

  Future<void> actualizarPerfil(Map<String, dynamic> valores) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) throw Exception("Usuario no autenticado");

    await _client.from('usuarios').update(valores).eq('id', userId);
  }

  Future<String> subirFotoPerfil(String rutaLocal) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) throw Exception("Usuario no autenticado");

    final archivo = File(rutaLocal);
    final fileName = archivo.uri.pathSegments.last;
    final storagePath = '$userId/$fileName';

    await _client.storage
        .from('perfil')
        .upload(
          storagePath,
          archivo,
          fileOptions: const FileOptions(upsert: true),
        );

    final publicUrl = _client.storage.from('perfil').getPublicUrl(storagePath);

    // Guarda la URL en la tabla usuarios
    await _client
        .from('usuarios')
        .update({'foto_url': publicUrl})
        .eq('id', userId);

    return publicUrl;
  }

  Future<double> obtenerProgresoAsociado({
    required String evaluacionId,
    required String asociadoId,
    required String dimensionId,
  }) async {
    final response = await _client
        .from('calificaciones')
        .select('comportamiento')
        .eq('id_asociado', asociadoId)
        .eq('id_empresa', evaluacionId)
        .eq('id_dimension', int.tryParse(dimensionId) ?? -1);

    return ScoringService.progresoDimension(response.length, dimensionId);
  }

  Future<double> obtenerProgresoDimension(
    String empresaId,
    String dimensionId,
  ) async {
    try {
      final response = await _client
          .from('calificaciones')
          .select('comportamiento')
          .eq('id_empresa', empresaId)
          .eq('id_dimension', int.tryParse(dimensionId) ?? -1);

      return ScoringService.progresoDimension(
        (response as List).length,
        dimensionId,
      );
    } catch (e) {
      return 0.0; // Return 0.0 in case of an error
    }
  }

  Future<void> guardarEvaluacionDraft(String evaluacionId) async {
    await _client
        .from('evaluaciones')
        .update({'finalizada': false})
        .eq('id', evaluacionId);
  }

  Future<void> finalizarEvaluacion(String evaluacionId) async {
    // 1. Marcar la evaluación como finalizada en la tabla correcta
    await _client
        .from('evaluaciones')
        .update({'finalizada': true})
        .eq('id', evaluacionId);
  }

  Future<double> calcularProgresoDimensionGlobal(
    String empresaId,
    String dimensionId,
  ) async {
    try {
      final response = await _client
          .from('calificaciones')
          .select('comportamiento')
          .eq('id_empresa', empresaId)
          .eq('id_dimension', int.tryParse(dimensionId) ?? -1);

      final evaluados =
          (response as List)
              .map((e) => e['comportamiento'].toString())
              .toSet()
              .length;

      return ScoringService.progresoDimension(evaluados, dimensionId);
    } catch (e) {
      return 0.0;
    }
  }

  Future<void> insertarPromediosDashboard({
    required String evaluacionId,
    required String dimension,
    required Map<String, double> promedios,
  }) async {
    final uuid = const Uuid();
    final now = DateTime.now().toIso8601String();

    final data =
        promedios.entries
            .map(
              (entry) => {
                'id': uuid.v4(),
                'evaluacion_id': evaluacionId,
                'dimension': dimension,
                'nivel': entry.key,
                'promedio': entry.value,
                'created_at': now,
              },
            )
            .toList();

    await _client.from('resultados_dashboard').insert(data);
  }

  Future<void> insertarPromediosSistemas({
    required String evaluacionId,
    required String dimension,
    required Map<String, int> conteos,
  }) async {
    final uuid = const Uuid();
    final now = DateTime.now().toIso8601String();

    final data =
        conteos.entries
            .map(
              (entry) => {
                'id': uuid.v4(),
                'evaluacion_id': evaluacionId,
                'dimension': dimension,
                'nivel': entry.key,
                'conteo_sistemas': entry.value,
                'created_at': now,
              },
            )
            .toList();

    await _client.from('promedios_sistemas').insert(data);
  }

  Future<void> uploadFile({
    required String bucket,
    required String path,
    required Uint8List bytes,
    String contentType = 'application/octet-stream',
  }) async {
    await _client.storage
        .from(bucket)
        .uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: contentType),
        );
  }

  Future<void> limpiarDatosEvaluacion() async {
    // Implementar lógica para limpiar datos de evaluaciones en Supabase
  }
  Future<void> cargarDatosParaTablas(
    String empresaId,
    String evaluacionId,
  ) async {
    final cacheService = EvaluacionCacheService();
    await cacheService.init();

    final cache = await cacheService.cargarTablas();
    if (cache.isNotEmpty) {
      TablasDimensionScreen.tablaDatos = cache;
      return;
    }

    try {
      final datos = await Supabase.instance.client
          .from('calificaciones')
          .select()
          .eq('id_empresa', empresaId)
          .eq('id_evaluacion', evaluacionId);
      // El adaptador debe estar bien implementado
      final nuevaTabla = CalificacionAdapter.toTablaDatos(
        List<Map<String, dynamic>>.from(datos),
      );
      await cacheService.guardarTablas(nuevaTabla);
      TablasDimensionScreen.tablaDatos = nuevaTabla;
    } catch (e) {
      throw Exception('Error al cargar datos para TablasScreen: $e');
    }
  }
}
