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
  String? _selectedChannelId;

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  CommsController get controller => widget.controller;

  SocialChatChannel? get _selectedChannel =>
      controller.socialChatChannels.firstWhere(
        (c) => c.id == _selectedChannelId,
        orElse: () => SocialChatChannel(
          id: _selectedChannelId ?? '',
          name: '',
        ),
      );

  Future<void> _send() async {
    final channelId = _selectedChannel?.id;
    if (channelId == null) return;
    await controller.sendSocialChatMessage(
      channelId: channelId,
      text: _textController.text,
    );
    if (mounted && controller.socialChatError == null) {
      _textController.clear();
    }
  }

  Future<void> _joinChannel(SocialChatChannel channel) async {
    await controller.joinSocialChatChannel(channel.id);
    if (!mounted) return;
    setState(() => _selectedChannelId = channel.id);
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;

    // Conversation list view (Messenger-style)
    if (_selectedChannelId == null) {
      return Column(
        children: [
          Card(
            elevation: 0,
            child: const ListTile(
              leading: CircleAvatar(child: Icon(Icons.forum_outlined)),
              title: Text('Social Chats'),
              subtitle: Text('Pick a conversation'),
            ),
          ),
          if (controller.socialChatChannelsError != null)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                controller.socialChatChannelsError!,
                style: const TextStyle(color: Color(0xFFB3261E), fontSize: 12),
              ),
            ),
          Expanded(
            child: controller.isLoadingSocialChatChannels
                ? const Center(child: CircularProgressIndicator())
                : controller.socialChatChannels.isEmpty
                    ? const Center(
                        child: Text('No social channels available.'),
                      )
                    : ListView.builder(
                        itemCount: controller.socialChatChannels.length,
                        itemBuilder: (context, index) {
                          final channel = controller.socialChatChannels[index];
                          return ListTile(
                            leading: CircleAvatar(
                              child: Text(channel.name.isNotEmpty
                                  ? channel.name[0].toUpperCase()
                                  : '?'),
                            ),
                            title: Text(channel.name),
                            subtitle: Text(
                              channel.operatorName != null
                                  ? '${channel.operatorName} · ${channel.isJoined ? 'Joined' : 'Not joined'}'
                                  : channel.isJoined ? 'Joined' : 'Not joined',
                              style: const TextStyle(fontSize: 12),
                            ),
                            trailing: channel.isJoined
                                ? const Icon(Icons.check_circle,
                                    color: Colors.green, size: 20)
                                : const Icon(Icons.add_circle_outline,
                                    color: Colors.grey, size: 20),
                            onTap: () => _joinChannel(channel),
                          );
                        },
                      ),
          ),
        ],
      );
    }

    // Active chat room view
    final channel = _selectedChannel;
    if (channel == null) {
      return const Center(child: Text('Channel not found.'));
    }

    return Column(
      children: [
        Card(
          elevation: 0,
          child: ListTile(
            leading: const CircleAvatar(child: Icon(Icons.forum_outlined)),
            title: Text(channel.name),
            subtitle: Text(channel.operatorName ?? 'Community lounge'),
            trailing: IconButton(
              tooltip: 'Back to conversations',
              onPressed: () => setState(() => _selectedChannelId = null),
              icon: const Icon(Icons.arrow_back),
            ),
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
                    child: Text('No messages yet. Start the conversation.'),
                  )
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
