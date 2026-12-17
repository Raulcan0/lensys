import 'package:supabase_flutter/supabase_flutter.dart';

/// Catálogo editable de la tabla `sistemas_asociados`.
class SistemasAsociadosRepository {
  SistemasAsociadosRepository([SupabaseClient? client])
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  Future<List<Map<String, dynamic>>> listar() async {
    final response = await _client.from('sistemas_asociados').select();
    return List<Map<String, dynamic>>.from(response);
  }

  Future<Map<String, dynamic>> agregar(String nombre) {
    return _client
        .from('sistemas_asociados')
        .insert({'nombre': nombre})
        .select()
        .single();
  }

  Future<void> eliminar(int id) async {
    await _client.from('sistemas_asociados').delete().eq('id', id);
  }

  Future<Map<String, dynamic>> editar(int id, String nuevoNombre) {
    return _client
        .from('sistemas_asociados')
        .update({'nombre': nuevoNombre})
        .eq('id', id)
        .select()
        .single();
  }
}
