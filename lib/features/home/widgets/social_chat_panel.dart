import 'package:flutter/material.dart';

import '../../../domain/entities/comms_data.dart';
import '../controllers/comms_controller.dart';
import 'social_voice_panel.dart';

class SocialChatPanel extends StatefulWidget {
  const SocialChatPanel({super.key, required this.controller});

  final CommsController controller;

  @override
  State<SocialChatPanel> createState() => _SocialChatPanelState();
}

class _SocialChatPanelState extends State<SocialChatPanel> {
  final _textController = TextEditingController();
  bool _hasDraft = false;

  CommsController get controller => widget.controller;

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final channelId = controller.socialChatChannel?.id;
    if (channelId == null || !_hasDraft) return;

    await controller.sendSocialChatMessage(
      channelId: channelId,
      text: _textController.text,
    );
    if (mounted && controller.socialChatError == null) {
      _textController.clear();
      setState(() => _hasDraft = false);
    }
  }

  String _timeLabel(DateTime value) {
    final time = value.toLocal();
    final hour = time.hour % 12 == 0 ? 12 : time.hour % 12;
    final minute = time.minute.toString().padLeft(2, '0');
    final period = time.hour < 12 ? 'AM' : 'PM';
    return '$hour:$minute $period';
  }

  Widget _messageBubble(
    BuildContext context,
    SocialChatMessage message,
    bool isMine,
  ) {
    final senderName = isMine
        ? 'You'
        : message.senderName.trim().isEmpty
        ? 'Rider'
        : message.senderName;
    final avatarUri = Uri.tryParse(message.senderAvatarUrl ?? '');
    final avatarUrl =
        avatarUri != null &&
            (avatarUri.scheme == 'http' || avatarUri.scheme == 'https') &&
            avatarUri.host.isNotEmpty
        ? avatarUri.toString()
        : null;
    final accent = isMine ? const Color(0xFF167C67) : const Color(0xFF526477);

    return Align(
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.82,
        ),
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
          decoration: BoxDecoration(
            color: isMine ? const Color(0xFFE7F5F0) : Colors.white,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(16),
              topRight: const Radius.circular(16),
              bottomLeft: Radius.circular(isMine ? 16 : 5),
              bottomRight: Radius.circular(isMine ? 5 : 16),
            ),
            border: Border.all(
              color: isMine ? const Color(0xFFCBE8DD) : const Color(0xFFE9ECEF),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 12,
                    backgroundColor: accent.withValues(alpha: 0.12),
                    backgroundImage: avatarUrl == null
                        ? null
                        : NetworkImage(avatarUrl),
                    child: avatarUrl == null
                        ? Text(
                            senderName[0].toUpperCase(),
                            style: TextStyle(
                              color: accent,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          )
                        : null,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      senderName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFF414A54),
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _timeLabel(message.createdAt),
                    style: const TextStyle(
                      color: Color(0xFF89919A),
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 7),
              Text(
                message.content,
                style: const TextStyle(
                  color: Color(0xFF20252B),
                  fontSize: 14,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final channel = controller.socialChatChannel;
    if (channel == null) {
      return _LoungeUnavailable(
        error: controller.socialChatError,
        onRetry: controller.socialChatError == null
            ? null
            : controller.refreshSocialChat,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SocialLoungeHeader(channel: channel),
        const SizedBox(height: 12),
        if (!channel.isJoined) ...[
          if (controller.socialChatError != null) ...[
            _SocialNoticeBanner(message: controller.socialChatError!),
            const SizedBox(height: 10),
          ],
          Expanded(
            child: _JoinLoungeCard(
              channelName: channel.name,
              isJoining: controller.isJoiningSocialChat,
              onJoin: controller.isJoiningSocialChat
                  ? null
                  : controller.joinSocialChatLounge,
            ),
          ),
        ] else ...[
          SocialVoicePanel(controller: controller),
          if (controller.socialChatError != null) ...[
            const SizedBox(height: 10),
            _SocialNoticeBanner(message: controller.socialChatError!),
          ],
          const SizedBox(height: 12),
          _SocialSectionHeading(
            title: 'Lounge messages',
            trailing: '${controller.socialChatMessages.length}',
          ),
          const SizedBox(height: 8),
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0xFFF0F4F2),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE3EAE6)),
              ),
              child: controller.socialChatMessages.isEmpty
                  ? const _QuietLoungeState()
                  : ListView.builder(
                      reverse: true,
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                      itemCount: controller.socialChatMessages.length,
                      itemBuilder: (context, index) {
                        final message =
                            controller.socialChatMessages[controller
                                    .socialChatMessages
                                    .length -
                                1 -
                                index];
                        return _messageBubble(
                          context,
                          message,
                          message.senderId == controller.currentParticipantId,
                        );
                      },
                    ),
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 4, 5, 4),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E7E4)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: TextField(
                    controller: _textController,
                    maxLength: 1000,
                    minLines: 1,
                    maxLines: 3,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      hintText: 'Message the lounge...',
                      counterText: '',
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(vertical: 10),
                    ),
                    onChanged: (value) {
                      final hasDraft = value.trim().isNotEmpty;
                      if (hasDraft != _hasDraft) {
                        setState(() => _hasDraft = hasDraft);
                      }
                    },
                    onSubmitted: (_) => _send(),
                  ),
                ),
                const SizedBox(width: 6),
                IconButton.filled(
                  tooltip: 'Send message',
                  style: IconButton.styleFrom(
                    backgroundColor: const Color(0xFF167C67),
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: const Color(0xFFDCE5E1),
                  ),
                  onPressed: controller.isSendingSocialChatMessage || !_hasDraft
                      ? null
                      : _send,
                  icon: controller.isSendingSocialChatMessage
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.arrow_upward_rounded),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _SocialLoungeHeader extends StatelessWidget {
  const _SocialLoungeHeader({required this.channel});

  final SocialChatChannel channel;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE6EBE8)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x08000000),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: const Color(0xFFE5F4EE),
            child: const Icon(
              Icons.forum_rounded,
              color: Color(0xFF167C67),
              size: 21,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  channel.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF20252B),
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  channel.operatorName ?? 'Community lounge · Chat and voice',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF68727D),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _SocialStatusPill(
            label: channel.isJoined ? 'JOINED' : 'JOIN LOUNGE',
            joined: channel.isJoined,
          ),
        ],
      ),
    );
  }
}

class _SocialStatusPill extends StatelessWidget {
  const _SocialStatusPill({required this.label, required this.joined});

  final String label;
  final bool joined;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: joined ? const Color(0xFFE5F4EE) : const Color(0xFFF1F3F5),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: joined ? const Color(0xFF167C67) : const Color(0xFF536274),
          fontSize: 9,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}

class _JoinLoungeCard extends StatelessWidget {
  const _JoinLoungeCard({
    required this.channelName,
    required this.isJoining,
    required this.onJoin,
  });

  final String channelName;
  final bool isJoining;
  final VoidCallback? onJoin;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFE6EBE8)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 66,
                height: 66,
                decoration: BoxDecoration(
                  color: const Color(0xFFE5F4EE),
                  borderRadius: BorderRadius.circular(21),
                ),
                child: const Icon(
                  Icons.groups_2_rounded,
                  color: Color(0xFF167C67),
                  size: 32,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Join $channelName',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0xFF20252B),
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 7),
              const Text(
                'Connect with nearby riders through lounge chat and optional voice.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Color(0xFF68727D),
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: onJoin,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF167C67),
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 46),
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(13),
                  ),
                ),
                icon: isJoining
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.group_add_outlined, size: 18),
                label: Text(isJoining ? 'Joining lounge...' : 'Join lounge'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SocialSectionHeading extends StatelessWidget {
  const _SocialSectionHeading({required this.title, required this.trailing});

  final String title;
  final String trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: const Color(0xFFE5F4EE),
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Icon(
            Icons.chat_bubble_outline_rounded,
            size: 16,
            color: Color(0xFF167C67),
          ),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              color: Color(0xFF20252B),
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: const Color(0xFFF1F3F5),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            trailing,
            style: const TextStyle(
              color: Color(0xFF68727D),
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

class _QuietLoungeState extends StatelessWidget {
  const _QuietLoungeState();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Icon(
                Icons.forum_outlined,
                color: Color(0xFF82918A),
                size: 25,
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'The lounge is quiet',
              style: TextStyle(
                color: Color(0xFF414A54),
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Start the conversation with nearby riders.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFF7C8790), fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

class _SocialNoticeBanner extends StatelessWidget {
  const _SocialNoticeBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF0EF),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.error_outline_rounded,
            size: 16,
            color: Color(0xFFB3261E),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: Color(0xFFB3261E),
                fontSize: 11,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LoungeUnavailable extends StatelessWidget {
  const _LoungeUnavailable({required this.error, required this.onRetry});

  final String? error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final hasError = error != null;
    return Center(
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFE6EBE8)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (hasError)
              const Icon(
                Icons.cloud_off_outlined,
                color: Color(0xFF8A5A00),
                size: 32,
              )
            else
              const SizedBox.square(
                dimension: 28,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: Color(0xFF167C67),
                ),
              ),
            const SizedBox(height: 14),
            Text(
              hasError ? 'Social lounge unavailable' : 'Loading your lounge',
              style: const TextStyle(
                color: Color(0xFF20252B),
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
            if (hasError) ...[
              const SizedBox(height: 7),
              Text(
                error!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0xFF68727D),
                  fontSize: 12,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Try again'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
