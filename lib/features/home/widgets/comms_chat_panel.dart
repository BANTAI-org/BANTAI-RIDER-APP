import 'package:flutter/material.dart';

import '../controllers/comms_controller.dart';

class CommsChatPanel extends StatefulWidget {
  const CommsChatPanel({super.key, required this.controller});

  final CommsController controller;

  @override
  State<CommsChatPanel> createState() => _CommsChatPanelState();
}

class _CommsChatPanelState extends State<CommsChatPanel> {
  final _messageController = TextEditingController();
  bool _hasDraft = false;

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _sendMessage() async {
    await widget.controller.sendMessage(_messageController.text);
    if (!mounted || widget.controller.commsError != null) return;
    _messageController.clear();
    setState(() => _hasDraft = false);
  }

  String _senderLabel(String? senderId) {
    if (senderId == null) return 'System';
    final visibleId = senderId.substring(
      0,
      senderId.length < 8 ? senderId.length : 8,
    );
    return 'Participant $visibleId';
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final channel = controller.activeChannel;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            children: [
              const CircleAvatar(
                radius: 27,
                backgroundColor: Color(0xFFB8E8C3),
                child: Icon(Icons.forum_outlined, color: Color(0xFF318A4A)),
              ),
              const SizedBox(height: 10),
              Text(
                channel?.channelName ?? 'Incident channel',
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                channel == null
                    ? 'No active incident channel is available.'
                    : controller.isCommsConnected
                    ? 'Live channel connected'
                    : 'Connecting to live channel…',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Color(0xFF858894), fontSize: 12),
              ),
              if (channel == null) ...[
                const SizedBox(height: 12),
                TextButton.icon(
                  onPressed: controller.refreshCommsChannel,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Refresh channel'),
                ),
              ],
            ],
          ),
        ),
        if (controller.commsError != null) ...[
          const SizedBox(height: 10),
          Text(
            controller.commsError!,
            style: const TextStyle(color: Color(0xFFB3261E), fontSize: 12),
          ),
        ],
        if (channel != null) ...[
          const SizedBox(height: 16),
          const Text(
            'Radio queue',
            style: TextStyle(color: Color(0xFF858894), fontSize: 12),
          ),
          const SizedBox(height: 8),
          Card(
            elevation: 0,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: controller.radioQueue.isEmpty
                  ? const Text('No one is waiting to speak.')
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final entry in controller.radioQueue)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Text('${entry.userName} · ${entry.status}'),
                          ),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Channel messages',
            style: TextStyle(color: Color(0xFF858894), fontSize: 12),
          ),
          const SizedBox(height: 8),
          if (controller.messages.isEmpty)
            const Card(
              elevation: 0,
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text('No messages yet.'),
              ),
            )
          else
            for (final message in controller.messages)
              Card(
                elevation: 0,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _senderLabel(message.senderId),
                        style: const TextStyle(
                          color: Color(0xFF858894),
                          fontSize: 11,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(message.content),
                    ],
                  ),
                ),
              ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: _messageController,
                  enabled: !controller.isSendingMessage,
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.send,
                  onChanged: (value) =>
                      setState(() => _hasDraft = value.trim().isNotEmpty),
                  onSubmitted: (_) => _sendMessage(),
                  decoration: const InputDecoration(
                    hintText: 'Write a message',
                    border: OutlineInputBorder(),
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: _hasDraft && !controller.isSendingMessage
                    ? _sendMessage
                    : null,
                icon: controller.isSendingMessage
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.send),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
