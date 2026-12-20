
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import 'qr_code_page.dart';

class ExamSelectionPage extends StatelessWidget {
  const ExamSelectionPage({super.key});

  String _getField(
    Map<String, dynamic> data,
    List<String> fieldNames, {
    String fallback = 'Not provided',
  }) {
    for (final field in fieldNames) {
      final value = data[field];

      if (value != null && value.toString().trim().isNotEmpty) {
        return value.toString();
      }
    }

    return fallback;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Select Examination Session'),
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('examinations')
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(
              child: Text('Unable to load examination sessions.'),
            );
          }

          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(),
            );
          }

          final examinations = snapshot.data?.docs ?? [];

          if (examinations.isEmpty) {
            return const Center(
              child: Text('No examination sessions available.'),
            );
          }

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'Choose an examination session to generate its QR code.',
                style: TextStyle(
                  fontSize: 15,
                  color: Colors.grey,
                ),
              ),

              const SizedBox(height: 16),

              ...examinations.map((exam) {
                final data = exam.data();

                // Firestore document ID, e.g. exam001.
                final examId = exam.id;

                final examName = _getField(
                  data,
                  ['examName', 'name', 'subject'],
                  fallback: 'Examination $examId',
                );

                final hall = _getField(
                  data,
                  ['hall'],
                );

                final date = _getField(
                  data,
                  ['date', 'examDate'],
                );

                final time = _getField(
                  data,
                  ['time', 'examTime', 'startTime'],
                );

                return Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: ListTile(
                    contentPadding: const EdgeInsets.all(16),
                    leading: const CircleAvatar(
                      backgroundColor: Colors.blue,
                      child: Icon(
                        Icons.assignment,
                        color: Colors.white,
                      ),
                    ),
                    title: Text(
                      examName,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Examination ID: $examId'),
                          Text('Hall: $hall'),
                          if (date != 'Not provided')
                            Text('Date: $date'),
                          if (time != 'Not provided')
                            Text('Time: $time'),
                        ],
                      ),
                    ),
                    trailing: const Icon(
                      Icons.qr_code_2,
                      color: Colors.blue,
                    ),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => ExamQrCodePage(
                            examId: examId,
                            examName: examName,
                            hall: hall,
                          ),
                        ),
                      );
                    },
                  ),
                );
              }),
            ],
          );
        },
      ),
    );
  }
}
