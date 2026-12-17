import 'package:lensys/custom/table_names.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Lecturas remotas que usa el dashboard cuando no hay datos en cache.
class DashboardRepository {
  DashboardRepository([SupabaseClient? client])
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  Future<List<Map<String, dynamic>>> detallesEvaluacion(
    String evaluacionId,
  ) async {
    final data = await _client
        .from(TableNames.detallesEvaluacion)
        .select()
        .eq('evaluacion_id', evaluacionId);
    return List<Map<String, dynamic>>.from(data as List<dynamic>);
  }
}
