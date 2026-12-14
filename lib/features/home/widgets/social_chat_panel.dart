import 'package:flutter/material.dart';

import '../../../domain/entities/comms_data.dart';
import '../controllers/comms_controller.dart';

class SocialChatPanel extends StatefulWidget {
  const SocialChatPanel({super.key, required this.controller});

  final CommsController controller;

  @override
  State<SocialChatPanel> createState() => _SocialChatPanelState();
}

class _SocialChatPanelState extends State<SocialChatPanel> {
  final _textController = TextEditingController();

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  CommsController get controller => widget.controller;

  SocialChatChannel? get _channel => controller.socialChatChannel;

  Future<void> _send() async {
    final channelId = _channel?.id;
    if (channelId == null) return;
    await controller.sendSocialChatMessage(
      channelId: channelId,
      text: _textController.text,
    );
    if (mounted && controller.socialChatError == null) {
      _textController.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final channel = _channel;

    if (channel == null) {
      return const Center(child: Text('No social channel available.'));
    }

    return Column(
      children: [
        Card(
          elevation: 0,
          child: ListTile(
            leading: const CircleAvatar(child: Icon(Icons.forum_outlined)),
            title: Text(channel.name),
            subtitle: Text(channel.operatorName ?? 'Community lounge'),
          ),
        ),
        if (controller.socialChatError != null)
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text(
              controller.socialChatError!,
              style: const TextStyle(color: Color(0xFFB3261E), fontSize: 12),
            ),
          ),
        Expanded(
          child: controller.socialChatMessages.isEmpty
              ? const Center(
                  child: Text('No messages yet. Start the conversation.'))
              : ListView.builder(
                  reverse: true,
                  itemCount: controller.socialChatMessages.length,
                  itemBuilder: (context, index) {
                    final message =
                        controller.socialChatMessages[controller
                                .socialChatMessages
                                .length -
                            1 -
                            index];
                    return Card(
                      elevation: 0,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundImage:
                              message.senderAvatarUrl == null
                                  ? null
                                  : NetworkImage(message.senderAvatarUrl!),
                          child: message.senderAvatarUrl == null
                              ? const Icon(Icons.person_outline)
                              : null,
                        ),
                        title: Text(message.senderName),
                        subtitle: Text(message.content),
                      ),
                    );
                  },
                ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _textController,
                maxLength: 1000,
                minLines: 1,
                maxLines: 3,
                decoration: const InputDecoration(
                  hintText: 'Write a message…',
                  counterText: '',
                  border: OutlineInputBorder(),
                ),
                onSubmitted: (_) => _send(),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              onPressed: controller.isSendingSocialChatMessage ? null : _send,
              icon: controller.isSendingSocialChatMessage
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.send),
            ),
          ],
        ),
      ],
    );
  }
}
