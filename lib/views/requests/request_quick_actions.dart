import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../models/chat_model.dart';
import '../../models/request_model.dart';
import '../../utils/request_status.dart';
import '../../viewmodels/chat_viewmodel.dart';
import '../../viewmodels/request_viewmodel.dart';
import '../chat/chat_detail_view.dart';
import 'update_status_sheet.dart';

const Color _navy = Color(0xFF2B5278);

// =============================================================================
// SPRINT 3: rules shared by long press and swipe
// =============================================================================

/// Which gesture actions a user may use on a request.
/// These match the buttons on the Request Details page.
class RequestGestureRules {
  /// Pending request that the user is allowed to handle.
  static bool canAcknowledge(RequestModel r, String role) {
    return RequestRules.canHandle(r, role) && r.status == RequestStatus.pending;
  }

  /// Acknowledged / In Progress request that the user may update.
  static bool canUpdateStatus(RequestModel r, String role) {
    return RequestRules.canHandle(r, role) &&
        r.status != RequestStatus.pending &&
        RequestStatus.nextOptions(r.status).isNotEmpty;
  }

  /// Resolved request created by the Assistant Invigilator.
  static bool canArchive(RequestModel r, String role) {
    final uid = FirebaseAuth.instance.currentUser?.uid;

    return role == 'Assistant Invigilator' &&
        r.createdBy == uid &&
        r.status == RequestStatus.resolved;
  }
}

// =============================================================================
// ACTIONS (used by the long press menu and the swipe gestures)
// =============================================================================

Future<void> acknowledgeRequest(BuildContext context, RequestModel req) async {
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

/// Asks for confirmation, then archives. Returns true if archived.
Future<bool> confirmAndArchiveRequest(
  BuildContext context,
  RequestModel req,
) async {
  final viewModel = context.read<RequestViewModel>();
  final messenger = ScaffoldMessenger.of(context);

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

  if (confirmed != true) return false;

  final success = await viewModel.archiveRequest(req.id);

  messenger.showSnackBar(
    SnackBar(
      content: Text(
        success
            ? 'Request archived.'
            : viewModel.errorMessage ?? 'Failed to archive request.',
      ),
    ),
  );

  return success;
}

Future<void> openRequestChat(BuildContext context, RequestModel req) async {
  final messenger = ScaffoldMessenger.of(context);
  final chatViewModel = context.read<ChatViewModel>();

  try {
    final chatId = await chatViewModel.createOrUpdateRequestChat(request: req);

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
    messenger.showSnackBar(
      SnackBar(content: Text('Failed to open request chat: $error')),
    );
  }
}

Future<void> copyRequestId(BuildContext context, RequestModel req) async {
  final messenger = ScaffoldMessenger.of(context);
  final code = req.requestCode.isNotEmpty ? req.requestCode : req.id;

  await Clipboard.setData(ClipboardData(text: code));

  messenger.showSnackBar(SnackBar(content: Text('Copied $code')));
}

// =============================================================================
// LONG PRESS: quick action menu
// =============================================================================

class _QuickAction {
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool primary;
  final Color? color;

  const _QuickAction({
    required this.label,
    required this.icon,
    required this.onTap,
    this.primary = false,
    this.color,
  });
}

/// Bottom sheet shown when a request card is long pressed.
/// The options depend on the user's role and the request status.
Future<void> showRequestQuickActions(
  BuildContext context, {
  required RequestModel request,
  required String role,
  required VoidCallback onViewDetails,
}) {
  // Light vibration to confirm the long press.
  HapticFeedback.mediumImpact();

  final actions = <_QuickAction>[];

  if (RequestGestureRules.canAcknowledge(request, role)) {
    actions.add(
      _QuickAction(
        label: 'Acknowledge Request',
        icon: Icons.check_circle_outline,
        primary: true,
        onTap: () => acknowledgeRequest(context, request),
      ),
    );
  } else if (RequestGestureRules.canUpdateStatus(request, role)) {
    actions.add(
      _QuickAction(
        label: 'Update Status',
        icon: Icons.sync,
        primary: true,
        onTap: () => showUpdateStatusSheet(context, request),
      ),
    );
  }

  if (RequestGestureRules.canArchive(request, role)) {
    actions.add(
      _QuickAction(
        label: 'Archive Request',
        icon: Icons.archive_outlined,
        primary: true,
        color: Colors.red.shade700,
        onTap: () => confirmAndArchiveRequest(context, request),
      ),
    );
  }

  actions.addAll([
    _QuickAction(
      label: 'Open Request Chat',
      icon: Icons.chat_bubble_outline,
      onTap: () => openRequestChat(context, request),
    ),
    _QuickAction(
      label: 'Copy Request ID',
      icon: Icons.copy_outlined,
      onTap: () => copyRequestId(context, request),
    ),
    _QuickAction(
      label: 'View Details',
      icon: Icons.open_in_new,
      onTap: onViewDetails,
    ),
  ]);

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (sheetContext) {
      final status = RequestRules.displayStatus(request);
      final code = request.requestCode.isNotEmpty
          ? request.requestCode
          : request.id;

      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Seat ${request.seatNumber} · $code',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    StatusChip(status: status),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  request.category,
                  style: const TextStyle(color: Colors.grey),
                ),
                const SizedBox(height: 14),
                for (final action in actions)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: action.primary
                          ? ElevatedButton.icon(
                              onPressed: () {
                                Navigator.pop(sheetContext);
                                if (context.mounted) action.onTap();
                              },
                              icon: Icon(action.icon, size: 20),
                              label: Text(action.label),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: action.color ?? _navy,
                                foregroundColor: Colors.white,
                              ),
                            )
                          : OutlinedButton.icon(
                              onPressed: () {
                                Navigator.pop(sheetContext);
                                if (context.mounted) action.onTap();
                              },
                              icon: Icon(action.icon, size: 20),
                              label: Text(action.label),
                            ),
                    ),
                  ),
                Center(
                  child: TextButton(
                    onPressed: () => Navigator.pop(sheetContext),
                    child: const Text('Cancel'),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

// =============================================================================
// SWIPE: acknowledge (right) and archive (left)
// =============================================================================

/// Adds swipe gestures to a request row.
/// - Swipe right: acknowledge (Pending request the user may handle).
/// - Swipe left: archive (Resolved request created by the Assistant).
/// Rows with no allowed swipe action are returned unchanged.
class SwipeableRequest extends StatelessWidget {
  final RequestModel request;
  final String role;
  final Widget child;

  const SwipeableRequest({
    super.key,
    required this.request,
    required this.role,
    required this.child,
  });

  Widget _background({
    required Color color,
    required IconData icon,
    required String label,
    required Alignment alignment,
  }) {
    return Container(
      color: color,
      alignment: alignment,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white),
          const SizedBox(width: 8),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canAcknowledge = RequestGestureRules.canAcknowledge(request, role);
    final canArchive = RequestGestureRules.canArchive(request, role);

    if (!canAcknowledge && !canArchive) return child;

    return Dismissible(
      key: ValueKey('swipe_${request.id}'),
      direction: canAcknowledge
          ? DismissDirection.startToEnd
          : DismissDirection.endToStart,
      background: canAcknowledge
          ? _background(
              color: _navy,
              icon: Icons.check_circle_outline,
              label: 'Acknowledge',
              alignment: Alignment.centerLeft,
            )
          : _background(
              color: Colors.red.shade700,
              icon: Icons.archive_outlined,
              label: 'Archive',
              alignment: Alignment.centerRight,
            ),
      // The row always springs back. The live Firestore stream updates the
      // list, so the row never has to be removed by the swipe itself.
      confirmDismiss: (direction) async {
        HapticFeedback.lightImpact();

        if (direction == DismissDirection.startToEnd) {
          acknowledgeRequest(context, request);
        } else {
          confirmAndArchiveRequest(context, request);
        }

        return false;
      },
      child: Material(color: Theme.of(context).colorScheme.surface, child: child),
    );
  }
}