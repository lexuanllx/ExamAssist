import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../models/request_model.dart';
import '../../utils/request_status.dart';

/// Vertical timeline: Pending -> Acknowledged -> In Progress -> Resolved.
class StatusTimeline extends StatelessWidget {
  final RequestModel request;

  const StatusTimeline({super.key, required this.request});

  // Time when the request reached [status] (from statusHistory).
  Timestamp? _timeFor(String status) {
    for (final entry in request.statusHistory.reversed) {
      if (entry['status'] == status) {
        return entry['at'] as Timestamp?;
      }
    }

    // Older requests have no history: use the creation time for Pending.
    if (status == RequestStatus.pending) return request.createdAt;

    return null;
  }

  String _format(Timestamp? time) {
    if (time == null) return '—';

    final d = time.toDate();
    final hh = d.hour.toString().padLeft(2, '0');
    final mm = d.minute.toString().padLeft(2, '0');

    return '$hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final steps = RequestStatus.timeline;

    var current = steps.indexOf(request.status);
    if (current < 0) current = 0;

    return Column(
      children: List.generate(steps.length, (i) {
        final done = i <= current;
        final isCurrent = i == current;
        final isLast = i == steps.length - 1;

        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: 26,
                child: Column(
                  children: [
                    Icon(
                      !done
                          ? Icons.radio_button_unchecked
                          : isCurrent
                              ? Icons.radio_button_checked
                              : Icons.check_circle,
                      size: 20,
                      color: done ? Colors.black87 : Colors.grey,
                    ),
                    if (!isLast)
                      Expanded(
                        child: Container(
                          width: 2,
                          color: i < current
                              ? Colors.black87
                              : Colors.grey.shade300,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 18),
                  child: Text(
                    steps[i],
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight:
                          isCurrent ? FontWeight.bold : FontWeight.normal,
                      color: done ? Colors.black87 : Colors.grey,
                    ),
                  ),
                ),
              ),
              Text(
                done ? _format(_timeFor(steps[i])) : '—',
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ),
        );
      }),
    );
  }
}