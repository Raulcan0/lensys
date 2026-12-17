import 'dart:io';

import 'package:lensys/evaluacion/domain/models/message.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Mensajes del chat (tabla `messages`) y fotos (bucket `chats`).
class ChatRepository {
  ChatRepository([SupabaseClient? client])
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  String? get userId => _client.auth.currentUser?.id;

  Future<void> sendMessage(String userId, String content) async {
    await _client.from('messages').insert({
      'user_id': userId,
      'content': content,
    });
  }

  /// Mensajes ordenados por fecha.
  Stream<List<Message>> messageStream() {
    return _client
        .from('messages')
        .stream(primaryKey: ['id'])
        .order('created_at', ascending: true)
        .map((maps) => maps.map((m) => Message.fromMap(m)).toList());
  }

  /// Sube la foto al bucket `chats`; devuelve la clave (vacía si falló).
  Future<String> subirFoto(String fileName, File file) {
    return _client.storage.from('chats').upload(fileName, file);
  }

  String urlPublicaFoto(String fileName) =>
      _client.storage.from('chats').getPublicUrl(fileName);
}
