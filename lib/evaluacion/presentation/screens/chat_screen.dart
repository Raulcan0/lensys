// ignore_for_file: use_build_context_synchronously

import 'dart:async';
import 'package:lensys/evaluacion/application/repositorios.dart';
import 'package:lensys/evaluacion/data/chat_repository.dart';
import 'package:lensys/evaluacion/data/notification_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lensys/evaluacion/domain/models/message.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:io';
import 'package:intl/intl.dart';

class ChatWidgetDrawer extends ConsumerStatefulWidget {
  const ChatWidgetDrawer({super.key});

  @override
  ConsumerState<ChatWidgetDrawer> createState() => _ChatWidgetDrawerState();
}

class _ChatWidgetDrawerState extends ConsumerState<ChatWidgetDrawer> {
  late final ChatRepository _chatService = ref.read(chatRepositoryProvider);
  final _textController = TextEditingController();
  final _scrollController = ScrollController();
  late final String _myUserId;
  List<Message> _previousMessages = [];
  StreamSubscription<List<Message>>? _msgSub;

  final Color chatColor = Colors.teal;
  final Color receivedColor = Colors.grey.shade200;

  @override
  void initState() {
    super.initState();
    _myUserId = _chatService.userId!;
    // Escuchar cambios en el stream y hacer scroll solo cuando hay nuevos mensajes
    _msgSub = _chatService.messageStream().listen((messages) {
      if (mounted && messages.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
      }
    });
  }

  Future<void> _tomarYSubirFoto() async {
    final picker = ImagePicker();
    final XFile? foto = await picker.pickImage(
      source: ImageSource.camera,
      imageQuality: 70,
    );
    if (foto != null) {
      final file = File(foto.path);
      final fileName =
          'chat_${DateTime.now().millisecondsSinceEpoch}_$_myUserId.jpg';
      // Mostrar feedback de carga
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const Center(child: CircularProgressIndicator()),
      );
      final res = await _chatService.subirFoto(fileName, file);
      Navigator.of(context).pop(); // Cerrar el dialogo de carga
      if (res.isNotEmpty) {
        final url = _chatService.urlPublicaFoto(fileName);
        await _chatService.sendMessage(_myUserId, url);
      } else {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo subir la foto')),
        );
      }
    }
  }

  void _scrollToBottom() {
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final drawerWidth =
        MediaQuery.of(context).size.width.clamp(280, 380).toDouble();

    return Drawer(
      width: drawerWidth,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            color: chatColor,
            child: Row(
              children: [
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.arrow_back, color: Colors.white),
                ),
                const Text(
                  'Chat',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
                const Spacer(),
                const Icon(Icons.chat_bubble_outline, color: Colors.white),
              ],
            ),
          ),
          Expanded(
            child: StreamBuilder<List<Message>>(
              stream: _chatService.messageStream() as Stream<List<Message>>?,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(child: Text('Error: [${snapshot.error}'));
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }

                final messages = snapshot.data!;
                final latestMessage =
                    messages.isNotEmpty ? messages.last : null;

                // Notificación solo si el último mensaje es de otro usuario y es nuevo
                if (_previousMessages.length < messages.length &&
                    latestMessage != null &&
                    latestMessage.userId != _myUserId) {
                  NotificationService.showInstantNotification(
                    id: 1,
                    title: "Evaluación completada",
                    body: "Has terminado de evaluar a Juan Pérez",
                    payload: "evaluacion_completa_juan",
                  );
                }
                _previousMessages = List.from(messages);

                return ListView.builder(
                  controller: _scrollController,
                  reverse: false, // Mostrar mensajes en orden natural
                  padding: const EdgeInsets.all(6),
                  itemCount: messages.length,
                  itemBuilder: (context, index) {
                    final msg = messages[index];
                    final isMe = msg.userId == _myUserId;
                    final isImage = msg.content.startsWith('http');

                    return Align(
                      alignment:
                          isMe ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.symmetric(vertical: 3),
                        padding: const EdgeInsets.all(10),
                        constraints: BoxConstraints(
                          maxWidth: drawerWidth * 0.75,
                        ),
                        decoration: BoxDecoration(
                          color: isMe ? chatColor : receivedColor,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            isImage
                                ? ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: Image.network(
                                    msg.content,
                                    fit: BoxFit.cover,
                                    width: drawerWidth * 0.65,
                                    errorBuilder:
                                        (context, error, stackTrace) =>
                                            Container(
                                              width: drawerWidth * 0.65,
                                              height: drawerWidth * 0.65 * 0.6,
                                              color: Colors.grey[200],
                                              child: const Icon(
                                                Icons.broken_image,
                                                color: Colors.black45,
                                              ),
                                            ),
                                  ),
                                )
                                : Text(
                                  msg.content,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: isMe ? Colors.white : Colors.black87,
                                  ),
                                ),
                            const SizedBox(height: 2),
                            Text(
                              DateFormat('HH:mm').format(
                                msg.createdAt is String
                                    ? DateTime.parse(msg.createdAt as String)
                                    : msg.createdAt,
                              ),
                              style: TextStyle(
                                fontSize: 9,
                                color: isMe ? Colors.white70 : Colors.black45,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(
              children: [
                IconButton(
                  icon: Icon(Icons.camera_alt, color: chatColor),
                  onPressed: _tomarYSubirFoto,
                ),
                Expanded(
                  child: TextField(
                    controller: _textController,
                    style: const TextStyle(fontSize: 13),
                    decoration: InputDecoration(
                      hintText: 'Mensaje...',
                      hintStyle: TextStyle(color: Colors.grey.shade500),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(20),
                        borderSide: BorderSide.none,
                      ),
                      filled: true,
                      fillColor: Colors.grey.shade100,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                    ),
                    onSubmitted: (text) async {
                      final trimmed = text.trim();
                      if (trimmed.isNotEmpty) {
                        await _chatService.sendMessage(_myUserId, trimmed);
                        _textController.clear();
                        WidgetsBinding.instance.addPostFrameCallback(
                          (_) => _scrollToBottom(),
                        );
                      }
                    },
                  ),
                ),
                IconButton(
                  icon: Icon(Icons.send, color: chatColor),
                  onPressed: () async {
                    final text = _textController.text.trim();
                    if (text.isNotEmpty) {
                      await _chatService.sendMessage(_myUserId, text);
                      _textController.clear();
                      WidgetsBinding.instance.addPostFrameCallback(
                        (_) => _scrollToBottom(),
                      );
                    }
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    // Cancelar el subscription y liberar controllers
    _msgSub?.cancel();
    _scrollController.dispose();
    _textController.dispose();
    super.dispose();
  }
}
