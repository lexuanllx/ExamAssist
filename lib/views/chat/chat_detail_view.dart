import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/chat_model.dart';
import '../../models/request_model.dart';
import '../../viewmodels/chat_viewmodel.dart';
import '../../services/speech_recognition_service.dart';
import '../requests/request_details_page.dart';
import 'group_information_view.dart';

class ChatDetailView extends StatefulWidget {
  final ChatModel chat;

  const ChatDetailView({super.key, required this.chat});

  @override
  State<ChatDetailView> createState() => _ChatDetailViewState();
}

class _ChatDetailViewState extends State<ChatDetailView> {
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  bool _isSending = false;

  final SpeechRecognitionService _speechService =
      SpeechRecognitionService.instance;
  bool _isListening = false;
  String _speechBaseText = '';

  String get _currentUserId => FirebaseAuth.instance.currentUser?.uid ?? '';

  String get _currentUserName {
    final user = FirebaseAuth.instance.currentUser;
    final displayName = user?.displayName?.trim() ?? '';
    if (displayName.isNotEmpty) return displayName;

    final email = user?.email ?? '';
    if (email.contains('@')) return email.split('@').first;

    return 'User';
  }

  String _formatTime(DateTime? dateTime) {
    if (dateTime == null) return '';
    final hour = dateTime.hour % 12 == 0 ? 12 : dateTime.hour % 12;
    final minute = dateTime.minute.toString().padLeft(2, '0');
    final period = dateTime.hour >= 12 ? 'PM' : 'AM';
    return '$hour:$minute $period';
  }

  Future<void> _toggleVoiceInput() async {
    if (_isSending) return;

    if (_isListening) {
      await _speechService.stopListening();
      if (mounted) setState(() => _isListening = false);
      return;
    }

    _speechBaseText = _messageController.text.trimRight();

    try {
      final available = await _speechService.startListening(
        onResult: (recognizedText, isFinal) {
          if (!mounted) return;

          final spokenText = recognizedText.trim();
          final combinedText = _speechBaseText.isEmpty
              ? spokenText
              : spokenText.isEmpty
              ? _speechBaseText
              : '$_speechBaseText $spokenText';

          _messageController.value = TextEditingValue(
            text: combinedText,
            selection: TextSelection.collapsed(offset: combinedText.length),
          );

          if (isFinal) {
            _speechBaseText = combinedText;
          }
        },
        onStatus: (status) {
          if (!mounted) return;
          final listening = status == 'listening';
          setState(() => _isListening = listening);
        },
        onError: (message) {
          if (!mounted) return;
          setState(() => _isListening = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Speech recognition error: $message')),
          );
        },
      );

      if (!mounted) return;

      if (!available) {
        setState(() => _isListening = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Speech recognition is unavailable. Please check microphone permission and speech services.',
            ),
          ),
        );
        return;
      }

      setState(() => _isListening = true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _isListening = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unable to start microphone: $error')),
      );
    }
  }

  Future<void> _sendMessage() async {
    if (_isSending) return;

    // Capture dependencies before any await so BuildContext is not used
    // across an asynchronous gap.
    final messenger = ScaffoldMessenger.of(context);
    final chatViewModel = context.read<ChatViewModel>();

    if (_isListening) {
      await _speechService.stopListening();
      if (mounted) setState(() => _isListening = false);
    }

    final text = _messageController.text.trim();
    if (text.isEmpty) return;

    final userId = _currentUserId;
    if (userId.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Please log in before sending a message.'),
        ),
      );
      return;
    }

    setState(() => _isSending = true);

    try {
      await chatViewModel.sendMessage(
        chatId: widget.chat.id,
        senderId: userId,
        senderName: _currentUserName,
        message: text,
      );
      _messageController.clear();
    } catch (error) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text('Failed to send message: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  Future<void> _openRequestInformation() async {
    final requestId = widget.chat.requestId;

    if (requestId == null || requestId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Request information is unavailable.')),
      );
      return;
    }

    try {
      final requestDoc = await FirebaseFirestore.instance
          .collection('requests')
          .doc(requestId)
          .get();

      if (!mounted) return;

      if (!requestDoc.exists) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('This request could not be found.')),
        );
        return;
      }

      final request = RequestModel.fromDoc(requestDoc);

      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => RequestDetailsPage(request: request)),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load request information: $error')),
      );
    }
  }

  @override
  void dispose() {
    _speechService.stopListening();
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isGroup = widget.chat.type == 'group';

    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FC),
      appBar: AppBar(
        actions: [
          if (!isGroup)
            IconButton(
              tooltip: 'Request information',
              icon: const Icon(Icons.info_outline),
              onPressed: _openRequestInformation,
            ),
          if (isGroup)
            IconButton(
              tooltip: 'Group information',
              icon: const Icon(Icons.info_outline),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => GroupInformationView(chat: widget.chat),
                  ),
                );
              },
            ),
        ],
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.chat.name.isNotEmpty
                  ? widget.chat.name
                  : (isGroup ? 'Group Chat' : 'Request Chat'),
              style: const TextStyle(fontSize: 18),
            ),
            Text(
              isGroup
                  ? (widget.chat.hall.isNotEmpty
                        ? widget.chat.hall
                        : 'Group conversation')
                  : (widget.chat.requestCode?.isNotEmpty == true
                        ? widget.chat.requestCode!
                        : 'Request conversation'),
              style: const TextStyle(fontSize: 12, color: Colors.black54),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<List<ChatMessageModel>>(
              stream: context.read<ChatViewModel>().watchMessages(
                widget.chat.id,
              ),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                    child: Text('Failed to load messages: ${snapshot.error}'),
                  );
                }

                if (snapshot.connectionState == ConnectionState.waiting &&
                    !snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }

                final messages = snapshot.data ?? [];

                if (messages.isEmpty) {
                  return const Center(
                    child: Text(
                      'No messages yet. Start the conversation!',
                      style: TextStyle(color: Colors.grey),
                    ),
                  );
                }

                return ListView.builder(
                  controller: _scrollController,
                  reverse: true,
                  padding: const EdgeInsets.fromLTRB(12, 16, 12, 16),
                  itemCount: messages.length,
                  itemBuilder: (context, index) {
                    final message = messages[messages.length - 1 - index];
                    final isMine = message.senderId == _currentUserId;

                    return Align(
                      alignment: isMine
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child: Container(
                        constraints: BoxConstraints(
                          maxWidth: MediaQuery.of(context).size.width * 0.76,
                        ),
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 13,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: isMine
                              ? const Color(0xFFDCEBFF)
                              : Colors.white,
                          borderRadius: BorderRadius.only(
                            topLeft: const Radius.circular(14),
                            topRight: const Radius.circular(14),
                            bottomLeft: Radius.circular(isMine ? 14 : 4),
                            bottomRight: Radius.circular(isMine ? 4 : 14),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.04),
                              blurRadius: 4,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (!isMine)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 4),
                                child: Text(
                                  message.senderName.isNotEmpty
                                      ? message.senderName
                                      : 'User',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.blueGrey,
                                  ),
                                ),
                              ),
                            Text(
                              message.message,
                              style: const TextStyle(fontSize: 15),
                            ),
                            const SizedBox(height: 4),
                            Align(
                              alignment: Alignment.bottomRight,
                              child: Text(
                                _formatTime(message.timestamp?.toDate()),
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: Colors.black45,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              color: Colors.white,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _messageController,
                          minLines: 1,
                          maxLines: 4,
                          textCapitalization: TextCapitalization.sentences,
                          decoration: InputDecoration(
                            hintText: 'Type a message...',
                            filled: true,
                            fillColor: const Color(0xFFF1F3F7),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 11,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(24),
                              borderSide: BorderSide.none,
                            ),
                          ),
                          onSubmitted: (_) => _sendMessage(),
                        ),
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        tooltip: _isListening
                            ? 'Stop voice input'
                            : 'Start voice input',
                        onPressed: _isSending ? null : _toggleVoiceInput,
                        icon: Icon(
                          _isListening ? Icons.mic : Icons.mic_none_rounded,
                          color: _isListening ? Colors.red : Colors.blueGrey,
                        ),
                      ),
                      IconButton(
                        onPressed: _isSending ? null : _sendMessage,
                        icon: _isSending
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.send_rounded),
                        color: Colors.blue,
                      ),
                    ],
                  ),
                  if (_isListening)
                    const Padding(
                      padding: EdgeInsets.only(top: 4, left: 8),
                      child: Row(
                        children: [
                          Icon(Icons.mic, size: 13, color: Colors.red),
                          SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              'Listening... Speak now. Tap the microphone to stop.',
                              style: TextStyle(fontSize: 11, color: Colors.red),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
