
import 'package:flutter/material.dart';

import '../../models/request_model.dart';
import 'request_details_page.dart';

class StaffAssignmentPage extends StatelessWidget {
  final RequestModel request;

  const StaffAssignmentPage({
    super.key,
    required this.request,
  });

  @override
  Widget build(BuildContext context) {
    final staffName = request.assignedToName ?? 'Assigned Invigilator';

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text(
          'ExamAssist',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        backgroundColor: Colors.white,
        elevation: 0,
        actions: const [
          Padding(
            padding: EdgeInsets.only(right: 16),
            child: Icon(Icons.notifications_none),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 10, 22, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 8),

              // Assignment success icon.
              Center(
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: const BoxDecoration(
                    color: Color(0xFFE7F2EB),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.check,
                    color: Color(0xFF287A4B),
                    size: 25,
                  ),
                ),
              ),

              const SizedBox(height: 12),

              const Center(
                child: Text(
                  'Staff assigned',
                  style: TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF172B4D),
                  ),
                ),
              ),

              const SizedBox(height: 8),

              const Center(
                child: Text(
                  'Your request has been automatically\n'
                  'assigned to an available staff member.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.5,
                    color: Colors.blueGrey,
                  ),
                ),
              ),

              const SizedBox(height: 30),

              // Request details.
              const Text(
                'REQUEST DETAILS',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: Colors.grey,
                ),
              ),

              const SizedBox(height: 10),

              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'Request ID: ${request.requestCode.isNotEmpty ? request.requestCode : "Not available"}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: Color(0xFF172B4D),
                      ),
                    ),
                  ),
                  Text(
                    'Hall ${request.hall} · Seat ${request.seatNumber}',
                    style: const TextStyle(
                      fontSize: 11,
                      color: Colors.blueGrey,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 8),

              Text(
                request.category,
                style: const TextStyle(fontSize: 12),
              ),

              const SizedBox(height: 20),
              const Divider(color: Color(0xFFD9DEE7)),
              const SizedBox(height: 22),

              const Text(
                'Assigned staff',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF172B4D),
                ),
              ),

              const SizedBox(height: 12),

              Text(
                staffName,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF172B4D),
                ),
              ),

              const SizedBox(height: 5),

              Text(
                'Invigilator · Hall ${request.hall}',
                style: const TextStyle(
                  fontSize: 11,
                  color: Colors.blueGrey,
                ),
              ),

              const SizedBox(height: 16),

              // Assignment method.
              const Text(
                'Matched automatically',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF285574),
                ),
              ),

              const SizedBox(height: 5),

              const Text(
                'Assigned based on staff availability and active workload.',
                style: TextStyle(
                  fontSize: 11,
                  height: 1.5,
                  color: Colors.blueGrey,
                ),
              ),

              const SizedBox(height: 24),

              // Notification information.
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.notifications_none,
                    size: 18,
                    color: Colors.blueGrey,
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'The assigned staff member can view this request '
                      'and respond through ExamAssist.',
                      style: TextStyle(
                        fontSize: 11,
                        height: 1.5,
                        color: Colors.blueGrey,
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 32),

              // Return to the request details page.
              SizedBox(
                width: double.infinity,
                height: 44,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(
                        builder: (context) => RequestDetailsPage(
                          request: request,
                        ),
                      ),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF285574),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  child: const Text(
                    'View Request',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
