import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

/// Usuario autenticado (consultor) y su perfil en la tabla `usuarios`.
class UsuarioRepository {
  UsuarioRepository([SupabaseClient? client])
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  User? get usuarioActual => _client.auth.currentUser;
  String? get userId => _client.auth.currentUser?.id;
  String? get email => _client.auth.currentUser?.email;

  /// Consulta la fila del usuario actual (si hay sesión).
  Future<Map<String, dynamic>?> obtenerPerfil() async {
    final user = _client.auth.currentUser;
    if (user == null) return null;
    return await _client
        .from('usuarios')
        .select()
        .eq('id', user.id)
        .maybeSingle();
  }

  /// Nombre y foto del usuario actual, con los valores por defecto del menú.
  Future<Map<String, dynamic>> obtenerNombreYFoto() async {
    final user = _client.auth.currentUser;
    if (user == null) return {'nombre': 'Usuario', 'foto_url': null};

    final data =
        await _client
            .from('usuarios')
            .select('nombre, foto_url')
            .eq('id', user.id)
            .maybeSingle();

    return {
      'nombre': data?['nombre'] ?? 'Usuario',
      'foto_url': data?['foto_url'],
    };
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

    await _client
        .from('usuarios')
        .update({'foto_url': publicUrl})
        .eq('id', userId);

    return publicUrl;
  }

  Future<void> cerrarSesion() => _client.auth.signOut();
}
