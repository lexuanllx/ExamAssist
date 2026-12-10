
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../models/request_model.dart';
import '../services/request_service.dart';

class RequestViewModel extends ChangeNotifier {
  final RequestService _service = RequestService();
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  String? errorMessage;
  bool isLoading = false;

  CollectionReference<Map<String, dynamic>> get _requests =>
      _db.collection('requests');

  // US01: Live stream of active requests.
  // If createdByUid is provided, only that user's requests
  // are returned.
  Stream<List<RequestModel>> watchActiveRequests({
    required String examId,
    String? createdByUid,
    String? assignedToUid,
  }) {
    Query<Map<String, dynamic>> query = _requests
        .where('examId', isEqualTo: examId)
        .where('isArchived', isEqualTo: false);

    if (createdByUid != null) {
      query = query.where(
        'createdBy',
        isEqualTo: createdByUid,
      );
    }

    if (assignedToUid != null) {
      query = query.where('assignedTo', isEqualTo: assignedToUid);
    }

    return query.snapshots().map((snapshot) {
      final list = snapshot.docs.map((doc) {
        final data = doc.data();

        debugPrint('========== REQUEST DEBUG ==========');
        debugPrint('Document ID: ${doc.id}');
        debugPrint('Firestore requestCode: ${data['requestCode']}');

        final request = RequestModel.fromDoc(doc);

        debugPrint('Model requestCode: ${request.requestCode}');
        debugPrint('===================================');

        return request;
      }).toList();

      list.sort((a, b) {
        final at = a.createdAt?.millisecondsSinceEpoch ?? 0;
        final bt = b.createdAt?.millisecondsSinceEpoch ?? 0;
        return bt.compareTo(at);
      });

      return list;
    });
  }

  // US02: Create request.
  // Question Clarification is automatically assigned
  // to the Invigilator.
  // Other categories remain unassigned.
  
  
  Future<RequestModel?> createRequest({
    required String examId,
    required String seatNumber,
    required String category,
    required String description,
  }) async {
    isLoading = true;
    errorMessage = null;
    notifyListeners();

    try {
      final requestId = await _service.createRequest(
        examId: examId,
        seatNumber: seatNumber,
        category: category,
        description: description,
      );

      final doc = await FirebaseFirestore.instance
          .collection('requests')
          .doc(requestId)
          .get();

      if (!doc.exists) {
        throw Exception('Created request could not be found.');
      }

      return RequestModel.fromDoc(doc);
    } catch (e) {
      errorMessage = e.toString().replaceFirst('Exception: ', '');
      return null;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }



  // Existing method retained for compatibility.
  Future<RequestModel?> submitQuestionClarification({
    required String examId,
    required String seatNumber,
    required String description,
  }) async {
    return await createRequest(
      examId: examId,
      seatNumber: seatNumber,
      category: 'Question Clarification',
      description: description,
    );
  }

  // US03: Update request information.
  Future<bool> updateRequest(
    String id,
    Map<String, dynamic> data, {
    Timestamp? expectedUpdatedAt,
  }) async {
    return _run(() async {
      await _service.updateRequest(
        id,
        data,
        expectedUpdatedAt: expectedUpdatedAt,
      );
    });
  }

  // Invigilator responds to Question Clarification.
  Future<bool> respondToRequest(
    String id,
    String response,
  ) async {
    return _run(() async {
      await _service.respondToRequest(id, response);
    });
  }

  // US04: Archive request.
  Future<bool> archiveRequest(String id) async {
    return _run(() async {
      await _service.archiveRequest(id);
    });
  }

  // Common loading and error handling.
  Future<bool> _run(Future<void> Function() action) async {
    isLoading = true;
    errorMessage = null;
    notifyListeners();

    try {
      await action();
      return true;
    } catch (e) {
      errorMessage = e
          .toString()
          .replaceFirst('Exception: ', '');

      return false;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Stream<RequestModel?> watchRequest(String id) => _service.watchRequest(id);

  Future<bool> updateStatus(String id, String newStatus, {String note = ''}) {
    return _run(() => _service.updateStatus(id, newStatus, note: note));
  }

  // Chief Invigilator assigns a request.
  Future<bool> assignRequest(String id, String uid, String name) {
    return _run(() => _service.updateRequest(
          id,
          {'assignedTo': uid, 'assignedToName': name},
        ));
  }

  Future<List<Map<String, String>>> loadInvigilators() async {
    final snap = await _db
      .collection('users')
      .where('role', isEqualTo: 'Invigilator')
      .get();

    return snap.docs
      .map((d) => {
        'id': d.id,
        'name': (d.data()['name'] ?? 'Invigilator').toString(),
      })
    .toList();
  }
}