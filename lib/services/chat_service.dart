import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/chat_model.dart';
import '../models/request_model.dart';

/// Firestore operations for Group Chats and Request-Based Chats.
/// Uses the existing top-level collection `chat`.
class ChatService {
  ChatService({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _chats =>
      _db.collection('chat');

  CollectionReference<Map<String, dynamic>> _messages(String chatId) =>
      _chats.doc(chatId).collection('messages');

  /// Watches chat rooms where memberIds contains [memberId].
  /// Pass the exact ID format stored in the chat document.
  Stream<List<ChatModel>> watchChatsForMember(String memberId) {
    return _chats.where('memberIds', arrayContains: memberId).snapshots().map((
      snapshot,
    ) {
      final chats = snapshot.docs.map(ChatModel.fromDoc).toList();
      chats.sort((a, b) {
        final aTime = a.lastMessageTime?.millisecondsSinceEpoch ?? 0;
        final bTime = b.lastMessageTime?.millisecondsSinceEpoch ?? 0;
        return bTime.compareTo(aTime);
      });
      return chats;
    });
  }

  /// Watches messages in chronological order.
  Stream<List<ChatMessageModel>> watchMessages(String chatId) {
    return _messages(chatId)
        .orderBy('timestamp')
        .snapshots()
        .map(
          (snapshot) => snapshot.docs.map(ChatMessageModel.fromDoc).toList(),
        );
  }

  /// Sends a message and updates the chat list preview together.
  Future<void> sendMessage({
    required String chatId,
    required String senderId,
    required String senderName,
    required String message,
  }) async {
    final text = message.trim();
    if (text.isEmpty) {
      throw ArgumentError('Message cannot be empty.');
    }

    final chatRef = _chats.doc(chatId);
    final messageRef = _messages(chatId).doc();
    final batch = _db.batch();

    batch.set(messageRef, {
      'senderId': senderId,
      'senderName': senderName,
      'message': text,
      'timestamp': FieldValue.serverTimestamp(),
      'readBy': [senderId],
    });

    batch.update(chatRef, {
      'lastMessage': text,
      'lastMessageTime': FieldValue.serverTimestamp(),
    });

    await batch.commit();
  }

  /// Creates or updates the examination's Group Chat.
  /// Membership is copied from examinations/{examinationId}.invigilatorIds.
  Future<String> createOrUpdateGroupChat({
    required String examinationId,
  }) async {
    final examDoc = await _db
        .collection('examinations')
        .doc(examinationId)
        .get();

    if (!examDoc.exists) {
      throw Exception('Examination not found: $examinationId');
    }

    final data = examDoc.data() ?? {};
    final hall = data['hall']?.toString() ?? '';
    final rawIds = data['invigilatorIds'] as List<dynamic>? ?? [];

    if (hall.isEmpty) {
      throw Exception('The examination does not have a hall assigned.');
    }

    final memberIds = rawIds
        .map((id) => id.toString())
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList();

    if (memberIds.isEmpty) {
      throw Exception('No Invigilators are assigned to this examination.');
    }

    // Reuse the manually-created Hall B document if it already exists.
    // This avoids creating a duplicate room with a second document ID.
    final existingSnapshot = await _chats
        .where('examinationId', isEqualTo: examinationId)
        .get();

    QueryDocumentSnapshot<Map<String, dynamic>>? existingDoc;
    for (final doc in existingSnapshot.docs) {
      final data = doc.data();
      if (data['type'] == 'group' && data['hall'] == hall) {
        existingDoc = doc;
        break;
      }
    }

    if (existingDoc != null) {
      await existingDoc.reference.update({
        'name': hall,
        'memberIds': memberIds,
      });
      return existingDoc.id;
    }

    final safeHall = hall.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    final chatId = 'group_${examinationId}_$safeHall';

    await _chats.doc(chatId).set({
      'type': 'group',
      'name': hall,
      'examinationId': examinationId,
      'hall': hall,
      'requestId': null,
      'memberIds': memberIds,
      'lastMessage': '',
      'lastMessageTime': null,
      'createdAt': FieldValue.serverTimestamp(),
    });

    return chatId;
  }

  /// Creates or updates a Request Chat.
  /// All current invigilatorIds for the examination become members.
  Future<String> createOrUpdateRequestChat({
    required RequestModel request,
  }) async {
    final examDoc = await _db
        .collection('examinations')
        .doc(request.examId)
        .get();

    if (!examDoc.exists) {
      throw Exception('Examination not found: ${request.examId}');
    }

    final examData = examDoc.data() ?? {};
    final examinationHall = examData['hall']?.toString() ?? '';

    if (request.hall.isNotEmpty &&
        examinationHall.isNotEmpty &&
        request.hall != examinationHall) {
      throw Exception('Request hall does not match the examination hall.');
    }

    final rawIds = examData['invigilatorIds'] as List<dynamic>? ?? [];
    final memberIds = rawIds
        .map((id) => id.toString())
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList();

    if (memberIds.isEmpty) {
      throw Exception('No Invigilators are assigned to this examination.');
    }

    final hall = request.hall.isNotEmpty ? request.hall : examinationHall;
    final chatId = 'request_${request.id}';

    await _chats.doc(chatId).set({
      'type': 'request',
      'name': request.category,
      'examinationId': request.examId,
      'hall': hall,
      'requestId': request.id,
      'requestCode': request.requestCode,
      'memberIds': memberIds,
      'lastMessage': '',
      'lastMessageTime': null,
      'createdAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    return chatId;
  }
}