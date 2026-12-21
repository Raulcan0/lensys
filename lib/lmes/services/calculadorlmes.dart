import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:lensys/lmes/models/empresa.dart';
import 'package:lensys/lmes/models/evaluacion.dart';
import 'package:lensys/lmes/models/opcion_multiple.dart';

class LmesCrudService {
  final supabase = Supabase.instance.client;

  static const String _tablaRespuestas = 'respuestas_lmes';

  // =========================
  // EMPRESAS
  // =========================
  Future<List<Empresa>> getEmpresas() async {
    final res = await supabase.from('empresalmes').select();
    return (res as List).map((e) => Empresa.fromMap(e)).toList();
  }

  Future<void> crearEmpresa(String nombre, int empleados) async {
    await supabase.from('empresalmes').insert({
      'nombre': nombre,
      'empleados_total': empleados,
    });
  }

  // =========================
  // EVALUACION
  // =========================
  Future<String> crearEvaluacion(String empresaId) async {
    final res =
        await supabase
            .from('evaluaciones_lmes')
            .insert({'empresa_id': empresaId, 'total': 0})
            .select()
            .single();

    return res['id'].toString();
  }

  // =========================
  // 🔥 CARGAR RESPUESTAS (LO QUE TE FALTABA)
  // =========================
  Future<Map<int, OpcionMultiple>> cargarRespuestas(String evaluacionId) async {
    final res = await supabase
        .from(_tablaRespuestas)
        .select()
        .eq('evaluacion_id', evaluacionId);

    final map = <int, OpcionMultiple>{};

    for (final row in res as List) {
      if (row is! Map<String, dynamic>) continue;

      final preguntaIdRaw = row['pregunta_id'];
      final valorRaw = row['valor'];

      final preguntaId =
          preguntaIdRaw is num
              ? preguntaIdRaw.toInt()
              : int.tryParse('$preguntaIdRaw');
      final valor =
          valorRaw is num ? valorRaw.toInt() : int.tryParse('$valorRaw');

      if (preguntaId == null) continue;
      map[preguntaId] = OpcionMultiple.fromValor(valor ?? 0);
    }

    return map;
  }

  // =========================
  // GUARDAR RESPUESTAS
  // =========================
  Future<void> guardarRespuestas(
    String evaluacionId,
    Map<int, OpcionMultiple> respuestas,
  ) async {
    final data =
        respuestas.entries.map((e) {
          return {
            'evaluacion_id': evaluacionId,
            'pregunta_id': e.key,
            'letra': e.value.etiqueta,
            'valor': e.value.valor,
          };
        }).toList();

    await supabase
        .from(_tablaRespuestas)
        .upsert(data, onConflict: 'evaluacion_id,pregunta_id');
  }

  Future<void> guardarRespuesta(
    String evaluacionId,
    int preguntaId,
    OpcionMultiple respuesta,
  ) async {
    await supabase.from(_tablaRespuestas).upsert({
      'evaluacion_id': evaluacionId,
      'pregunta_id': preguntaId,
      'letra': respuesta.etiqueta,
      'valor': respuesta.valor,
    }, onConflict: 'evaluacion_id,pregunta_id');
  }

  // =========================
  // TOTAL
  // =========================
  Future<void> actualizarTotal(String evalId, double total) async {
    await supabase
        .from('evaluaciones_lmes')
        .update({'total': total})
        .eq('id', evalId);
  }

  // =========================
  // GET EVALUACIONES
  // =========================
  Future<List<Evaluacion>> getEvaluaciones(String empresaId) async {
    final res = await supabase
        .from('evaluaciones_lmes')
        .select()
        .eq('empresa_id', empresaId)
        .order('created_at', ascending: false);

    return (res as List).map((e) => Evaluacion.fromMap(e)).toList();
  }
}
