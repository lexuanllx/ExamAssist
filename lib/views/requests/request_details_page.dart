import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/request_model.dart';
import '../../models/chat_model.dart';
import '../../viewmodels/chat_viewmodel.dart';
import '../chat/chat_detail_view.dart';
import '../../utils/request_status.dart';
import '../../viewmodels/request_viewmodel.dart';
import '../dashboards/dashboard_view.dart';
import 'status_timeline.dart';
import 'update_status_sheet.dart';

const Color _navy = Color(0xFF2B5278);

/// Live request details. The page listens to the request document,
/// so status changes made by other staff appear without refreshing.
class RequestDetailsPage extends StatelessWidget {
  final RequestModel request;
  final String role;

  /// Sprint 3: true when shown inside the landscape two-pane layout
  /// (no app bar, and no page to pop when the request is archived).
  final bool embedded;

  /// Called after a successful archive when [embedded] is true.
  final VoidCallback? onClosed;

  const RequestDetailsPage({
    super.key,
    required this.request,
    this.role = 'Assistant Invigilator',
    this.embedded = false,
    this.onClosed,
  });

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<RequestModel?>(
      stream: context.read<RequestViewModel>().watchRequest(request.id),
      initialData: request,
      builder: (context, snapshot) {
        final req = snapshot.data;

        if (req == null) {
          return Scaffold(
            appBar: embedded
                ? null
                : AppBar(title: const Text('Request Details')),
            body: const Center(child: Text('This request no longer exists.')),
          );
        }

        return Scaffold(
          backgroundColor: Colors.white,
          appBar: embedded
              ? null
              : AppBar(
                  backgroundColor: Colors.white,
                  elevation: 0,
                  foregroundColor: const Color(0xFF172B4D),
                  title: const Text(
                    'Request Details',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                ),
          body: SafeArea(child: _body(context, req)),
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  String _raisedText(RequestModel req) {
    final createdAt = req.createdAt?.toDate();

    if (createdAt == null) return 'Submission time unavailable';

    final time = TimeOfDay.fromDateTime(createdAt);
    final hour = time.hourOfPeriod == 0 ? 12 : time.hourOfPeriod;
    final minute = time.minute.toString().padLeft(2, '0');
    final period = time.period == DayPeriod.am ? 'AM' : 'PM';
    final timeText = '$hour:$minute $period';

    final now = DateTime.now();

    if (createdAt.year == now.year &&
        createdAt.month == now.month &&
        createdAt.day == now.day) {
      return 'Raised today at $timeText';
    }

    final day = createdAt.day.toString().padLeft(2, '0');
    final month = createdAt.month.toString().padLeft(2, '0');

    return 'Raised on $day/$month/${createdAt.year} at $timeText';
  }

  String _dateText(Timestamp? timestamp) {
    if (timestamp == null) return 'Date unavailable';

    final date = timestamp.toDate();

    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];

    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }

  Widget _title(String text) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.bold,
        color: Color(0xFF172B4D),
      ),
    );
  }

  Widget _button(String label, VoidCallback onPressed, {Color? color}) {
    return SizedBox(
      width: double.infinity,
      height: 46,
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: color ?? _navy,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        ),
        child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Page body
  // ---------------------------------------------------------------------------

  Widget _body(BuildContext context, RequestModel req) {
    final status = RequestRules.displayStatus(req);
    final delayed = RequestRules.isDelayed(req);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Delayed banner.
          if (delayed) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                border: Border.all(color: Colors.red.shade200),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  const Icon(Icons.error_outline, color: Colors.red),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Delayed: pending beyond the time limit '
                      '($kEscalationMinutes min). '
                      'Escalated to the Chief Invigilator.',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],

          // Request code and Live tag.
          Row(
            children: [
              Expanded(
                child: Text(
                  'REQUEST #${req.requestCode.isNotEmpty ? req.requestCode : req.id}',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: Colors.grey,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
              const LivePill(),
            ],
          ),

          const SizedBox(height: 10),

          Text(
            req.category,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: Color(0xFF172B4D),
            ),
          ),

          const SizedBox(height: 6),

          Text(
            _raisedText(req),
            style: const TextStyle(fontSize: 12, color: Colors.blueGrey),
          ),

          const SizedBox(height: 12),

          StatusChip(status: status),

          const SizedBox(height: 18),

          // Location card.
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFF4F6FA),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Hall ${req.hall} · ${req.seatNumber}',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF172B4D),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Icon(
                      Icons.access_time,
                      size: 14,
                      color: Colors.blueGrey,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _dateText(req.createdAt),
                      style: const TextStyle(
                        fontSize: 10,
                        color: Colors.blueGrey,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 22),

          _title('Request description'),
          const SizedBox(height: 8),
          Text(
            req.description,
            style: const TextStyle(
              fontSize: 12,
              height: 1.6,
              color: Colors.blueGrey,
            ),
          ),

          const SizedBox(height: 22),

          // Responsible person.
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              border: Border.all(color: const Color(0xFFE5EAF1)),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const CircleAvatar(
                  radius: 17,
                  backgroundColor: Color(0xFFF0F3FA),
                  child: Icon(
                    Icons.people_outline,
                    color: Colors.blueGrey,
                    size: 19,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'RESPONSIBLE PERSON',
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                          color: Colors.blueGrey,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        req.assignedToName ?? 'Assistant Invigilator',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF172B4D),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        req.assignedToName == null
                            ? 'Handled by the Assistant Invigilator'
                            : 'Assigned staff',
                        style: const TextStyle(
                          fontSize: 10,
                          color: Colors.blueGrey,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Response / note (older requests and Resolved notes).
          if (req.response.isNotEmpty) ...[
            const SizedBox(height: 22),
            _title('Response / Instructions'),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.green.shade50,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                req.response,
                style: const TextStyle(fontSize: 12, height: 1.5),
              ),
            ),
          ],

          const SizedBox(height: 22),

          // Status timeline.
          _title('Status Timeline'),
          const SizedBox(height: 12),
          StatusTimeline(request: req),

          const SizedBox(height: 20),

          // Buttons depend on the role and the status.
          ..._actions(context, req),

          const SizedBox(height: 12),

          _button(
            'Open Request Chat',
            () => _openRequestChat(context, req),
            color: const Color(0xFF424242),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Request Chat
  // ---------------------------------------------------------------------------

  Future<void> _openRequestChat(BuildContext context, RequestModel req) async {
    final messenger = ScaffoldMessenger.of(context);

    try {
      final chatId = await context
          .read<ChatViewModel>()
          .createOrUpdateRequestChat(request: req);

      final chatDoc = await FirebaseFirestore.instance
          .collection('chat')
          .doc(chatId)
          .get();

      if (!context.mounted) return;

      if (!chatDoc.exists) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Unable to open this request chat.')),
        );
        return;
      }

      final chat = ChatModel.fromDoc(chatDoc);

      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => ChatDetailView(chat: chat)),
      );
    } catch (error) {
      if (!context.mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text('Failed to open request chat: $error')),
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Role-based actions
  // ---------------------------------------------------------------------------

  List<Widget> _actions(BuildContext context, RequestModel req) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    final isAssistant = role == 'Assistant Invigilator';
    final isCreator = req.createdBy == uid;
    final canHandle = RequestRules.canHandle(req, role);

    final widgets = <Widget>[];

    // Acknowledge (Pending) or Update Status (Acknowledged / In Progress).
    if (canHandle && req.status == RequestStatus.pending) {
      widgets.add(
        _button('Acknowledge Request', () => _acknowledge(context, req)),
      );
    } else if (canHandle && RequestStatus.nextOptions(req.status).isNotEmpty) {
      widgets.add(
        _button('Update Status', () => showUpdateStatusSheet(context, req)),
      );
    }

    // Edit: only the creator, only while Pending.
    if (isAssistant && isCreator && req.status == RequestStatus.pending) {
      if (widgets.isNotEmpty) widgets.add(const SizedBox(height: 10));

      widgets.add(
        _button('Edit Request', () {
          showDialog(
            context: context,
            builder: (_) =>
                RequestFormDialog(existing: req, examId: req.examId),
          );
        }),
      );
    }

    // Archive: only the creator, only after Resolved.
    if (isAssistant && isCreator && req.status == RequestStatus.resolved) {
      widgets.add(
        _button('Archive Request', () => _confirmArchive(context, req)),
      );
    }

    // View-only note for an Assistant who cannot update this request.
    if (widgets.isEmpty &&
        isAssistant &&
        req.status != RequestStatus.resolved) {
      widgets.add(
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFB2F5DC),
            borderRadius: BorderRadius.circular(8),
          ),
          child: const Text(
            'View only. Update Status appears when the request is '
            'assigned to you.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12),
          ),
        ),
      );
    }

    return widgets;
  }

  Future<void> _acknowledge(BuildContext context, RequestModel req) async {
    final viewModel = context.read<RequestViewModel>();
    final messenger = ScaffoldMessenger.of(context);

    final success = await viewModel.updateStatus(
      req.id,
      RequestStatus.acknowledged,
    );

    messenger.showSnackBar(
      SnackBar(
        content: Text(
          success
              ? 'Request acknowledged.'
              : viewModel.errorMessage ?? 'Failed to acknowledge request.',
        ),
      ),
    );
  }

  Future<void> _confirmArchive(BuildContext context, RequestModel req) async {
    final viewModel = context.read<RequestViewModel>();
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Archive Request'),
        content: Text(
          'Are you sure you want to archive request '
          '${req.requestCode.isNotEmpty ? req.requestCode : req.id}?\n\n'
          'This request will be removed from the active request list '
          'but its historical record will be retained.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade700,
              foregroundColor: Colors.white,
            ),
            child: const Text('Archive'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    final success = await viewModel.archiveRequest(req.id);

    if (success) {
      if (embedded) {
        onClosed?.call();
      } else {
        navigator.pop();
      }
    }

    messenger.showSnackBar(
      SnackBar(
        content: Text(
          success
              ? 'Request archived.'
              : viewModel.errorMessage ?? 'Failed to archive request.',
        ),
      ),
    );
  }
}
