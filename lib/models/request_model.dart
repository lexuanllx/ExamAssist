import 'package:cloud_firestore/cloud_firestore.dart';

// Represents one examination assistance request stored in Firestore.
class RequestModel {
  final String id;
  final String requestCode; // Human-readable ID, e.g. REQ001
  final String examId;
  final String seatNumber;
  final String hall;
  final String category;
  final String description;
  final String status;

  final String? assignedTo;
  final String? assignedToName;

  final String createdBy;
  final String response;
  final bool isArchived;

  final Timestamp? createdAt;
  final Timestamp? updatedAt;

  // Stores the history of request status changes.
  final List<Map<String, dynamic>> statusHistory;

  const RequestModel({
    required this.id,
    required this.requestCode,
    required this.examId,
    required this.seatNumber,
    required this.hall,
    required this.category,
    required this.description,
    required this.status,
    this.assignedTo,
    this.assignedToName,
    required this.createdBy,
    required this.response,
    required this.isArchived,
    this.createdAt,
    this.updatedAt,
    this.statusHistory = const [],
  });

  factory RequestModel.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? {};

    return RequestModel(
      id: doc.id,
      requestCode: data['requestCode']?.toString() ?? '',
      examId: data['examId'] ?? '',
      seatNumber: data['seatNumber'] ?? '',
      hall: data['hall'] ?? '',
      category: data['category'] ?? 'Other Assistance',
      description: data['description'] ?? '',
      status: data['status'] ?? 'Pending',

      assignedTo: data['assignedTo'] as String?,
      assignedToName: data['assignedToName'] as String?,

      createdBy: data['createdBy'] ?? '',
      response: data['response'] ?? '',
      isArchived: data['isArchived'] ?? false,

      createdAt: data['createdAt'] as Timestamp?,
      updatedAt: data['updatedAt'] as Timestamp?,

      statusHistory: (data['statusHistory'] as List<dynamic>? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList(),
    );
  }
}
