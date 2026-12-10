
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'id_generator_service.dart';
import '../utils/request_status.dart';
import '../models/request_model.dart';

class RequestService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  CollectionReference<Map<String, dynamic>> get _requests =>
      _db.collection('requests');

  // Create a request.
  // Only Question Clarification is automatically assigned
  // to the examination's Invigilator.
  Future<String> createRequest({
    required String examId,
    required String seatNumber,
    required String category,
    required String description,
  }) async {
    try {
      final currentUser = _auth.currentUser;

      if (currentUser == null) {
        throw Exception('User is not logged in.');
      }

      String? assignedTo;
      String? assignedToName;
      String? hall;

      // Retrieve examination information.
      final examDoc =
          await _db.collection('examinations').doc(examId).get();

      if (!examDoc.exists) {
        throw Exception('Examination not found.');
      }

      final examData = examDoc.data()!;

      hall = examData['hall'] as String?;

      // Only Question Clarification needs an Invigilator.
      // Only Question Clarification needs an Invigilator.
      if (category == 'Question Clarification') {
        final invigilatorIds =
            examData['invigilatorIds'] as List<dynamic>?;

        if (invigilatorIds == null || invigilatorIds.isEmpty) {
          throw Exception(
            'No Invigilators are assigned to this examination.',
          );
        }

        // Retrieve all assigned Invigilator profiles.
        final invigilators = <Map<String, dynamic>>[];

        for (final id in invigilatorIds) {
          final invigilatorId = id.toString();

          final invigilatorDoc = await _db
              .collection('users')
              .doc(invigilatorId)
              .get();

          if (!invigilatorDoc.exists) continue;

          final data = invigilatorDoc.data()!;

          if (data['role'] == 'Invigilator') {
            invigilators.add({
              'id': invigilatorId,
              'name': data['name'] ?? 'Invigilator',
            });
          }
        }

        if (invigilators.isEmpty) {
          throw Exception(
            'No valid Invigilators were found.',
          );
        }

        // Count active requests assigned to each Invigilator.
        int lowestCount = 999999;
        Map<String, dynamic>? selectedInvigilator;

        for (final invigilator in invigilators) {
          final countSnapshot = await _db
              .collection('requests')
              .where('examId', isEqualTo: examId)
              .where('assignedTo', isEqualTo: invigilator['id'])
              .where('isArchived', isEqualTo: false)
              .where('status', whereIn: [
                'Pending',
                'Acknowledged',
                'In Progress',
                'Escalated',
              ])
              .count()
              .get();

          final count = countSnapshot.count ?? 0;

          if (count < lowestCount) {
            lowestCount = count;
            selectedInvigilator = invigilator;
          }
        }

        // Assign to the Invigilator with the fewest active requests.
        assignedTo = selectedInvigilator!['id'] as String;
        assignedToName = selectedInvigilator['name'] as String;
      }
      
      final idGenerator = IdGeneratorService();
      final requestCode = await idGenerator.generateRequestId();

      // Create the request in Firestore.
      final requestRef = await _requests.add({
        'requestCode': requestCode,
        'examId': examId,
        'hall': hall,
        'seatNumber': seatNumber.trim(),
        'category': category,
        'description': description.trim(),

        // UID is used internally for routing.
        // Name is displayed in the application.
        // Both are null for other categories.
        'assignedTo': assignedTo,
        'assignedToName': assignedToName,

        'createdBy': currentUser.uid,
        'status': 'Pending',
        'response': '',
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
        'isArchived': false,
        'archivedAt': null,

        'statusHistory': [
          {
            'status': 'Pending',
            'at': Timestamp.now(),
            'by': currentUser.uid,
            'note': '',
          }
        ],
      });

      return requestRef.id;
    } catch (e) {
      throw Exception(
        'Failed to create request: ${e.toString().replaceFirst('Exception: ', '')}',
      );
    }
  }

  // Update request information.
  Future<void> updateRequest(
    String id,
    Map<String, dynamic> data, {
    Timestamp? expectedUpdatedAt,
  }) async {
    final ref = _requests.doc(id);

    await _db.runTransaction((transaction) async {
      final snapshot = await transaction.get(ref);

      if (!snapshot.exists) {
        throw Exception('This request no longer exists.');
      }

      final currentUpdatedAt =
          snapshot.data()?['updatedAt'] as Timestamp?;

      if (expectedUpdatedAt != null &&
          currentUpdatedAt != null &&
          currentUpdatedAt != expectedUpdatedAt) {
        throw Exception(
          'This request was updated by someone else. Please reopen it.',
        );
      }

      transaction.update(ref, {
        ...data,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  // Invigilator submits a response.
  Future<void> respondToRequest(
    String id,
    String response,
  ) async {
    await updateRequest(id, {
      'response': response.trim(),
      'status': 'Resolved',
    });
  }

  // Archive request without permanently deleting it.
  Future<void> archiveRequest(String id) async {
    await updateRequest(id, {
      'isArchived': true,
      'archivedAt': FieldValue.serverTimestamp(),
    });
  }

  // Live stream of one request.
Stream<RequestModel?> watchRequest(String id) {
  return _requests.doc(id).snapshots().map(
        (doc) => doc.exists ? RequestModel.fromDoc(doc) : null,
      );
}

// Acknowledge / In Progress / Resolved, with history and permission check.
Future<void> updateStatus(
  String id,
  String newStatus, {
  String note = '',
}) async {
  final user = _auth.currentUser;
  if (user == null) throw Exception('User is not logged in.');

  final ref = _requests.doc(id);

  await _db.runTransaction((transaction) async {
    final snapshot = await transaction.get(ref);

    if (!snapshot.exists) {
      throw Exception('This request no longer exists.');
    }

    final data = snapshot.data()!;
    final current = data['status'] as String? ?? 'Pending';

    if (!RequestStatus.nextOptions(current).contains(newStatus)) {
      throw Exception('Cannot change status from $current to $newStatus.');
    }

    final assignedTo = data['assignedTo'] as String?;
    final createdBy = data['createdBy'] as String?;

    final allowed = assignedTo == user.uid ||
        (assignedTo == null && createdBy == user.uid);

    if (!allowed) {
      throw Exception('You are not allowed to update this request.');
    }

    transaction.update(ref, {
      'status': newStatus,
      if (newStatus == RequestStatus.resolved && note.trim().isNotEmpty)
        'response': note.trim(),
      'updatedAt': FieldValue.serverTimestamp(),
      'statusHistory': FieldValue.arrayUnion([
        {
          'status': newStatus,
          'at': Timestamp.now(),
          'by': user.uid,
          'note': note.trim(),
        }
      ]),
    });
  });
}
}