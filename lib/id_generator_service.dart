import 'package:cloud_firestore/cloud_firestore.dart';

class IdGeneratorService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  Future<String> generateUserId(String role) async {
    String prefix;

    switch (role) {
      case 'Chief Invigilator':
        prefix = 'ChiefInvigilator';
        break;
      case 'Invigilator':
        prefix = 'Invigilator';
        break;
      case 'Assistant Invigilator':
        prefix = 'AssistantInvigilator';
        break;
      default:
        throw Exception('Invalid user role.');
    }

    final counterRef =
        _db.collection('systemCounters').doc('user_$prefix');

    final nextNumber = await _db.runTransaction<int>((transaction) async {
      final snapshot = await transaction.get(counterRef);

      final currentNumber =
          (snapshot.data()?['lastNumber'] as int?) ?? 0;

      final newNumber = currentNumber + 1;

      transaction.set(counterRef, {
        'lastNumber': newNumber,
      });

      return newNumber;
    });

    return '$prefix${nextNumber.toString().padLeft(3, '0')}';
  }

  Future<String> generateRequestId() async {
    final counterRef =
        _db.collection('systemCounters').doc('requests');

    final nextNumber = await _db.runTransaction<int>((transaction) async {
      final snapshot = await transaction.get(counterRef);

      final currentNumber =
          (snapshot.data()?['lastNumber'] as int?) ?? 0;

      final newNumber = currentNumber + 1;

      transaction.set(counterRef, {
        'lastNumber': newNumber,
      });

      return newNumber;
    });

    return 'REQ${nextNumber.toString().padLeft(3, '0')}';
  }
}