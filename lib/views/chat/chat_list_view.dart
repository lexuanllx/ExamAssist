import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/chat_model.dart';
import '../../viewmodels/chat_viewmodel.dart';
import 'chat_detail_view.dart';

class ChatListView extends StatefulWidget {
  const ChatListView({super.key});

  @override
  State<ChatListView> createState() => _ChatListViewState();
}

class _ChatListViewState extends State<ChatListView> {
  @override
  void initState() {
    super.initState();

    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          context.read<ChatViewModel>().loadChats(uid);
        }
      });
    }
  }

  String _formatTime(DateTime? dateTime) {
    if (dateTime == null) return '';

    final now = DateTime.now();
    final sameDay =
        now.year == dateTime.year &&
        now.month == dateTime.month &&
        now.day == dateTime.day;

    if (sameDay) {
      final hour = dateTime.hour % 12 == 0 ? 12 : dateTime.hour % 12;
      final minute = dateTime.minute.toString().padLeft(2, '0');
      final period = dateTime.hour >= 12 ? 'PM' : 'AM';
      return '$hour:$minute $period';
    }

    return '${dateTime.day}/${dateTime.month}/${dateTime.year}';
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = FirebaseAuth.instance.currentUser;

    if (currentUser == null) {
      return const Center(child: Text('Please log in to view your chats.'));
    }

    return Consumer<ChatViewModel>(
      builder: (context, viewModel, child) {
        if (viewModel.isLoading && viewModel.chats.isEmpty) {
          return const Center(child: CircularProgressIndicator());
        }

        if (viewModel.errorMessage != null && viewModel.chats.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Failed to load chats.\n${viewModel.errorMessage}',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }

        if (viewModel.chats.isEmpty) {
          return const Center(
            child: Text(
              'No chats available.',
              style: TextStyle(color: Colors.grey),
            ),
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.symmetric(vertical: 8),
          itemCount: viewModel.chats.length,
          separatorBuilder: (context, index) =>
              const Divider(height: 1, indent: 76),
          itemBuilder: (context, index) {
            final ChatModel chat = viewModel.chats[index];
            final isGroup = chat.type == 'group';
            final time = chat.lastMessageTime?.toDate();

            return ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 6,
              ),
              leading: CircleAvatar(
                radius: 25,
                backgroundColor: isGroup
                    ? Colors.blue.shade50
                    : Colors.orange.shade50,
                child: Icon(
                  isGroup ? Icons.groups_outlined : Icons.chat_outlined,
                  color: isGroup ? Colors.blue : Colors.orange,
                ),
              ),
              title: Text(
                chat.name.isNotEmpty
                    ? chat.name
                    : (isGroup ? 'Group Chat' : 'Request Chat'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                isGroup
                    ? (chat.lastMessage.isNotEmpty
                          ? chat.lastMessage
                          : 'Group conversation')
                    : (chat.requestCode?.isNotEmpty == true
                          ? chat.requestCode!
                          : 'Request conversation'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (time != null)
                    Text(
                      _formatTime(time),
                      style: const TextStyle(color: Colors.grey, fontSize: 11),
                    ),
                  const SizedBox(height: 5),
                  Text(
                    isGroup ? 'Group' : 'Request',
                    style: TextStyle(
                      color: isGroup ? Colors.blue : Colors.orange,
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => ChatDetailView(chat: chat)),
                );
              },
            );
          },
        );
      },
    );
  }
}