import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

/// Tiempo máximo de espera de una llamada al servidor antes de tratarla
/// como "sin conexión".
const tiempoMaximoServidor = Duration(seconds: 15);

/// true si el error se debe a falta de conexión (no hubo respuesta del
/// servidor), y no a un error del servidor (permisos, datos inválidos...).
bool esErrorDeConexion(Object e) {
  if (e is SocketException ||
      e is TimeoutException ||
      e is HandshakeException ||
      e is http.ClientException) {
    return true;
  }
  // El SDK de Storage envuelve los errores de red en StorageException con
  // el tipo de error en lugar de un código HTTP.
  if (e is StorageException) return int.tryParse(e.statusCode ?? '') == null;
  if (e is PostgrestException || e is AuthException) {
    final m = e.toString();
    return m.contains('SocketException') ||
        m.contains('Failed host lookup') ||
        m.contains('ClientException');
  }
  final m = e.toString();
  return m.contains('SocketException') ||
      m.contains('Failed host lookup') ||
      m.contains('Connection refused') ||
      m.contains('Connection closed') ||
      m.contains('Network is unreachable') ||
      m.contains('ClientException');
}
