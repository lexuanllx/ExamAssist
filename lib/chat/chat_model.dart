import 'package:cloud_firestore/cloud_firestore.dart';

/// A chat room stored in the top-level `chat` collection.
class ChatModel {
  final String id;
  final String type;
  final String name;
  final String examinationId;
  final String hall;
  final String? requestId;
  final String? requestCode;
  final List<String> memberIds;
  final String lastMessage;
  final Timestamp? lastMessageTime;
  final Timestamp? createdAt;

  const ChatModel({
    required this.id,
    required this.type,
    required this.name,
    required this.examinationId,
    required this.hall,
    this.requestId,
    this.requestCode,
    required this.memberIds,
    this.lastMessage = '',
    this.lastMessageTime,
    this.createdAt,
  });

  factory ChatModel.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? {};
    return ChatModel(
      id: doc.id,
      type: data['type']?.toString() ?? '',
      name: data['name']?.toString() ?? '',
      examinationId: data['examinationId']?.toString() ?? '',
      hall: data['hall']?.toString() ?? '',
      requestId: data['requestId']?.toString(),
      requestCode: data['requestCode']?.toString(),
      memberIds: (data['memberIds'] as List<dynamic>? ?? [])
          .map((id) => id.toString())
          .toList(),
      lastMessage: data['lastMessage']?.toString() ?? '',
      lastMessageTime: data['lastMessageTime'] is Timestamp
          ? data['lastMessageTime'] as Timestamp
          : null,
      createdAt: data['createdAt'] is Timestamp
          ? data['createdAt'] as Timestamp
          : null,
    );
  }

  Map<String, dynamic> toMap() => {
    'type': type,
    'name': name,
    'examinationId': examinationId,
    'hall': hall,
    'requestId': requestId,
    'memberIds': memberIds,
    'lastMessage': lastMessage,
    'lastMessageTime': lastMessageTime,
    'createdAt': createdAt,
  };
}

/// A message stored in `chat/{chatId}/messages`.
class ChatMessageModel {
  final String id;
  final String senderId;
  final String senderName;
  final String message;
  final Timestamp? timestamp;
  final List<String> readBy;

  const ChatMessageModel({
    required this.id,
    required this.senderId,
    required this.senderName,
    required this.message,
    this.timestamp,
    this.readBy = const [],
  });

  factory ChatMessageModel.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? {};
    return ChatMessageModel(
      id: doc.id,
      senderId: data['senderId']?.toString() ?? '',
      senderName: data['senderName']?.toString() ?? '',
      message: data['message']?.toString() ?? '',
      timestamp: data['timestamp'] is Timestamp
          ? data['timestamp'] as Timestamp
          : null,
      readBy: (data['readBy'] as List<dynamic>? ?? [])
          .map((id) => id.toString())
          .toList(),
    );
  }

  Map<String, dynamic> toMap() => {
    'senderId': senderId,
    'senderName': senderName,
    'message': message,
    'timestamp': timestamp,
    'readBy': readBy,
  };
}