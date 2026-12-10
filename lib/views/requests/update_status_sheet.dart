import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/request_model.dart';
import '../../utils/request_status.dart';
import '../../viewmodels/request_viewmodel.dart';

/// Bottom sheet where staff choose the next status and add a note.
Future<void> showUpdateStatusSheet(BuildContext context, RequestModel request) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (_) => _UpdateStatusSheet(request: request),
  );
}

class _UpdateStatusSheet extends StatefulWidget {
  final RequestModel request;

  const _UpdateStatusSheet({required this.request});

  @override
  State<_UpdateStatusSheet> createState() => _UpdateStatusSheetState();
}

class _UpdateStatusSheetState extends State<_UpdateStatusSheet> {
  final noteController = TextEditingController();

  late final List<String> options;
  String? selected;

  bool saving = false;

  @override
  void initState() {
    super.initState();

    options = RequestStatus.nextOptions(widget.request.status);

    if (options.isNotEmpty) {
      selected = options.first;
    }
  }

  @override
  void dispose() {
    noteController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (selected == null || saving) return;

    setState(() => saving = true);

    final viewModel = context.read<RequestViewModel>();
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    final success = await viewModel.updateStatus(
      widget.request.id,
      selected!,
      note: noteController.text.trim(),
    );

    if (!mounted) return;

    if (success) {
      navigator.pop();

      messenger.showSnackBar(
        SnackBar(content: Text('Status updated to $selected.')),
      );
    } else {
      setState(() => saving = false);

      messenger.showSnackBar(
        SnackBar(
          content: Text(viewModel.errorMessage ?? 'Failed to update status.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final request = widget.request;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        MediaQuery.of(context).viewInsets.bottom + 20,
      ),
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

            const SizedBox(height: 16),

            const Text(
              'Update Status',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 4),

            Text(
              'Seat ${request.seatNumber}',
              style: const TextStyle(color: Colors.grey),
            ),

            const SizedBox(height: 12),

            // Current status (cannot be selected again).
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              enabled: false,
              leading: const Icon(Icons.radio_button_unchecked),
              title: Text(request.status),
              trailing: const Text('Current'),
            ),

            // Next statuses.
            ...options.map((status) {
              final isSelected = status == selected;

              return ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  isSelected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                ),
                title: Text(status),
                onTap: saving
                    ? null
                    : () {
                        setState(() => selected = status);
                      },
              );
            }),

            if (options.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'There are no further status updates available.',
                  style: TextStyle(color: Colors.grey),
                ),
              ),

            const SizedBox(height: 8),

            TextField(
              controller: noteController,
              enabled: !saving && options.isNotEmpty,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Note (optional)',
                hintText: 'e.g. Checking the question',
                border: OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 16),

            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton(
                onPressed: saving || selected == null ? null : _save,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF2B5278),
                  foregroundColor: Colors.white,
                ),
                child: saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Update Status'),
              ),
            ),

            Center(
              child: TextButton(
                onPressed: saving ? null : () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
