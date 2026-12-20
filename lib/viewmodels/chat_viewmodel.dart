import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/chat_model.dart';
import '../models/request_model.dart';
import '../services/chat_service.dart';

/// Manages Chat List state and exposes message streams to chat screens.
class ChatViewModel extends ChangeNotifier {
  ChatViewModel({ChatService? chatService})
    : _chatService = chatService ?? ChatService();

  final ChatService _chatService;

  StreamSubscription<List<ChatModel>>? _chatSubscription;

  List<ChatModel> _chats = [];
  bool _isLoading = false;
  String? _errorMessage;

  List<ChatModel> get chats => List.unmodifiable(_chats);
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  /// Starts listening to chat rooms for the supplied member ID.
  ///
  /// Use the exact ID format currently stored in Firestore memberIds.
  /// The temporary tester can use `Invigilator001`.
  Future<void> loadChats(String memberId) async {
    await _chatSubscription?.cancel();

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    _chatSubscription = _chatService
        .watchChatsForMember(memberId)
        .listen(
          (items) {
            _chats = items;
            _isLoading = false;
            _errorMessage = null;
            notifyListeners();
          },
          onError: (Object error) {
            _isLoading = false;
            _errorMessage = error.toString();
            notifyListeners();
          },
        );
  }

  /// Provides a real-time stream of messages for a chat room.
  Stream<List<ChatMessageModel>> watchMessages(String chatId) {
    return _chatService.watchMessages(chatId);
  }

  /// Sends a message to the selected chat room.
  Future<void> sendMessage({
    required String chatId,
    required String senderId,
    required String senderName,
    required String message,
  }) {
    return _chatService.sendMessage(
      chatId: chatId,
      senderId: senderId,
      senderName: senderName,
      message: message,
    );
  }

  /// Creates or refreshes the Group Chat using current examination assignment.
  Future<String> createOrUpdateGroupChat({required String examinationId}) {
    return _chatService.createOrUpdateGroupChat(examinationId: examinationId);
  }

  /// Creates or refreshes a Request Chat using current examination assignment.
  Future<String> createOrUpdateRequestChat({required RequestModel request}) {
    return _chatService.createOrUpdateRequestChat(request: request);
  }

  @override
  void dispose() {
    _chatSubscription?.cancel();
    super.dispose();
  }
}