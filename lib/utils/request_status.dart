import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../models/request_model.dart';

/// A request that stays Pending for this many minutes is shown as Escalated.
const int kEscalationMinutes = 10;

/// Status names and the allowed status flow.
class RequestStatus {
  static const String pending = 'Pending';
  static const String acknowledged = 'Acknowledged';
  static const String inProgress = 'In Progress';
  static const String resolved = 'Resolved';
  static const String escalated = 'Escalated';

  /// Order shown in the status timeline.
  static const List<String> timeline = [
    pending,
    acknowledged,
    inProgress,
    resolved,
  ];

  static Color color(String status) {
    switch (status) {
      case resolved:
        return Colors.green;
      case inProgress:
        return Colors.blue;
      case acknowledged:
        return Colors.teal;
      case escalated:
        return Colors.red;
      default:
        return Colors.orange;
    }
  }

  /// Statuses a staff member may move to from [current].
  static List<String> nextOptions(String current) {
    switch (current) {
      case pending:
        return [acknowledged];
      case acknowledged:
        return [inProgress, resolved];
      case inProgress:
        return [resolved];
      default:
        return [];
    }
  }
}

/// Business rules that depend on the request and the logged-in user.
class RequestRules {
  /// Pending for too long (computed on the device, not stored).
  static bool isDelayed(RequestModel r) {
    if (r.isArchived || r.status != RequestStatus.pending) return false;

    final created = r.createdAt?.toDate();
    if (created == null) return false;

    return DateTime.now().difference(created).inMinutes >= kEscalationMinutes;
  }

  /// Status shown on screen (Pending becomes Escalated when delayed).
  static String displayStatus(RequestModel r) {
    return isDelayed(r) ? RequestStatus.escalated : r.status;
  }

  /// Who may acknowledge / update the status:
  /// - Invigilator: requests assigned to them.
  /// - Assistant Invigilator: their own requests that are not assigned
  ///   to anyone (handled by the Assistant), or assigned to them.
  /// - Chief Invigilator: view only.
  static bool canHandle(RequestModel r, String role) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return false;

    if (r.assignedTo == uid) return true;

    if (role == 'Assistant Invigilator') {
      return r.assignedTo == null && r.createdBy == uid;
    }

    return false;
  }
}

/// Small coloured status label.
class StatusChip extends StatelessWidget {
  final String status;

  const StatusChip({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    final color = RequestStatus.color(status);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        status,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// "Live" tag shown beside real-time lists.
class LivePill extends StatelessWidget {
  const LivePill({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFF3A3A3A),
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.circle, size: 8, color: Colors.greenAccent),
          SizedBox(width: 5),
          Text(
            'Live',
            style: TextStyle(color: Colors.white, fontSize: 10),
          ),
        ],
      ),
    );
  }
}