import 'dart:async';

import 'package:flutter/material.dart';

import '../controllers/comms_controller.dart';
import '../../../domain/entities/comms_data.dart';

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

  String _senderLabel(
    CommsController controller,
    String? senderId,
    String? senderName,
  ) {
    if (senderId == null) return 'System';
    if (senderName != null && senderName.isNotEmpty) return senderName;
    final participantName = controller.participantNameFor(senderId);
    if (participantName != null) return participantName;
    final visibleId = senderId.substring(
      0,
      senderId.length < 8 ? senderId.length : 8,
    );
    return 'Participant $visibleId';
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
    CommsController controller,
    CommsMessage message,
  ) {
    final senderName = _senderLabel(
      controller,
      message.senderId,
      message.senderName,
    );
    final isSystem = message.senderId == null;
    final isMine = message.senderId == controller.currentParticipantId;
    final alignment = isSystem
        ? Alignment.center
        : isMine
        ? Alignment.centerRight
        : Alignment.centerLeft;
    final backgroundColor = isSystem
        ? const Color(0xFFF1F3F5)
        : isMine
        ? const Color(0xFFFFECEB)
        : Colors.white;
    final accentColor = isMine
        ? const Color(0xFFE6001A)
        : const Color(0xFF318A4A);

    return Align(
      alignment: alignment,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.82,
        ),
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
          decoration: BoxDecoration(
            color: backgroundColor,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(16),
              topRight: const Radius.circular(16),
              bottomLeft: Radius.circular(isMine ? 16 : 5),
              bottomRight: Radius.circular(isMine ? 5 : 16),
            ),
            border: Border.all(
              color: isMine
                  ? const Color(0xFFFFD1CE)
                  : const Color(0xFFE9ECEF),
            ),
          ),
          child: Column(
            crossAxisAlignment: isSystem
                ? CrossAxisAlignment.center
                : CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: isSystem ? MainAxisSize.min : MainAxisSize.max,
                children: [
                  if (isSystem)
                    const Icon(
                      Icons.info_outline,
                      size: 14,
                      color: Color(0xFF68727D),
                    )
                  else
                    CircleAvatar(
                      radius: 12,
                      backgroundColor: accentColor.withValues(alpha: 0.12),
                      backgroundImage: message.senderAvatarUrl == null
                          ? null
                          : NetworkImage(message.senderAvatarUrl!),
                      child: message.senderAvatarUrl == null
                          ? Text(
                              senderName.isEmpty
                                  ? '?'
                                  : senderName[0].toUpperCase(),
                              style: TextStyle(
                                color: accentColor,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            )
                          : null,
                    ),
                  if (!isSystem) const SizedBox(width: 7),
                  if (isSystem)
                    Text(
                      senderName,
                      style: const TextStyle(
                        color: Color(0xFF68727D),
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    )
                  else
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
                  if (!isSystem) const SizedBox(width: 8),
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
                textAlign: isSystem ? TextAlign.center : TextAlign.start,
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
    final controller = widget.controller;
    final channel = controller.activeChannel;
    if (!controller.isIncidentRoomChatOpen) {
      return _IncidentRoomPicker(controller: controller);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _ActiveIncidentRoomHeader(
          controller: controller,
          channelName: channel?.channelName ?? 'Incident room',
        ),
        const SizedBox(height: 14),
        if (channel != null && controller.canMarkActiveIncidentEnRoute) ...[
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF7E5),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFFFE0A3)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Chat is available. Voice opens when you are en route.',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: controller.isSelectingIncidentRoom
                      ? null
                      : () => controller.respondToIncident(
                          incidentId: channel.incidentId,
                          status: 'en_route',
                        ),
                  icon: const Icon(Icons.navigation_outlined, size: 18),
                  label: const Text('Mark en route to enable voice'),
                ),
              ],
            ),
          ),
        ],
        if (controller.commsError != null) ...[
          const SizedBox(height: 10),
          _NoticeBanner(
            icon: Icons.error_outline,
            message: controller.commsError!,
            color: const Color(0xFFB3261E),
            background: const Color(0xFFFFF0EF),
          ),
        ],
        if (controller.participantNamesError != null) ...[
          const SizedBox(height: 8),
          _NoticeBanner(
            icon: Icons.people_outline,
            message: controller.participantNamesError!,
            color: const Color(0xFF8A5A00),
            background: const Color(0xFFFFF8E8),
          ),
        ],
        if (channel != null) ...[
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFFE9ECEF)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _SectionHeading(
                  icon: Icons.mic_none_rounded,
                  title: 'Radio queue',
                  trailing: '${controller.radioQueue.length}',
                ),
                const SizedBox(height: 10),
                if (controller.radioQueue.isEmpty)
                  const Row(
                    children: [
                      Icon(
                        Icons.check_circle_outline,
                        color: Color(0xFF318A4A),
                        size: 18,
                      ),
                      SizedBox(width: 8),
                      Text(
                        'The channel is clear',
                        style: TextStyle(
                          color: Color(0xFF68727D),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  )
                else
                  for (final entry in controller.radioQueue)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 15,
                            backgroundColor:
                                entry.status.toLowerCase() == 'speaking'
                                ? const Color(0xFFE6F4EA)
                                : const Color(0xFFF1F3F5),
                            child: Icon(
                              entry.status.toLowerCase() == 'speaking'
                                  ? Icons.mic
                                  : Icons.mic_none,
                              size: 16,
                              color:
                                  entry.status.toLowerCase() == 'speaking'
                                  ? const Color(0xFF318A4A)
                                  : const Color(0xFF68727D),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  entry.userName,
                                  style: const TextStyle(
                                    color: Color(0xFF20252B),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                if (entry.responderAgency != null)
                                  Text(
                                    entry.responderAgency!,
                                    style: const TextStyle(
                                      color: Color(0xFF89919A),
                                      fontSize: 10,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          _StatusPill(
                            label: entry.status,
                            active: entry.status.toLowerCase() == 'speaking',
                          ),
                        ],
                      ),
                    ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 4),
            decoration: BoxDecoration(
              color: const Color(0xFFF0F2F4),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _SectionHeading(
                  icon: Icons.forum_outlined,
                  title: 'Messages',
                  trailing: '${controller.messages.length}',
                ),
                const SizedBox(height: 14),
                if (controller.messages.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 24,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Column(
                      children: [
                        Icon(
                          Icons.chat_bubble_outline_rounded,
                          size: 28,
                          color: Color(0xFF89919A),
                        ),
                        SizedBox(height: 8),
                        Text(
                          'No messages yet',
                          style: TextStyle(
                            color: Color(0xFF414A54),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        SizedBox(height: 3),
                        Text(
                          'Send an update to everyone in this incident room.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Color(0xFF89919A),
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  for (final message in controller.messages)
                    _messageBubble(context, controller, message),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFFE1E5E9)),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x08000000),
                  blurRadius: 12,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: Row(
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
                      hintText: 'Message incident room',
                      hintStyle: TextStyle(
                        color: Color(0xFF89919A),
                        fontSize: 14,
                      ),
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 10,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                IconButton.filled(
                  style: IconButton.styleFrom(
                    backgroundColor: const Color(0xFFE6001A),
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: const Color(0xFFE2E5E8),
                    disabledForegroundColor: Colors.white,
                  ),
                  tooltip: 'Send message',
                  onPressed: _hasDraft && !controller.isSendingMessage
                      ? _sendMessage
                      : null,
                  icon: controller.isSendingMessage
                      ? const SizedBox(
                          width: 18,
                          height: 18,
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

class _ActiveIncidentRoomHeader extends StatelessWidget {
  const _ActiveIncidentRoomHeader({
    required this.controller,
    required this.channelName,
  });

  final CommsController controller;
  final String channelName;

  @override
  Widget build(BuildContext context) {
    final isOwner = controller.isActiveIncidentOwner;
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 8, 14, 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE9ECEF)),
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
          IconButton.filledTonal(
            onPressed: () => controller.closeIncidentRoomChat(),
            tooltip: 'Back to incident rooms',
            style: IconButton.styleFrom(
              backgroundColor: const Color(0xFFF1F3F5),
              foregroundColor: const Color(0xFF414A54),
            ),
            icon: const Icon(Icons.arrow_back_rounded),
          ),
          const SizedBox(width: 4),
          CircleAvatar(
            radius: 23,
            backgroundColor: isOwner
                ? const Color(0xFFE6F4EA)
                : const Color(0xFFEAF1FF),
            child: Icon(
              isOwner ? Icons.emergency_outlined : Icons.groups_2_outlined,
              color: isOwner
                  ? const Color(0xFF318A4A)
                  : const Color(0xFF3B67A5),
              size: 22,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  channelName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF20252B),
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: controller.isCommsConnected
                            ? const Color(0xFF318A4A)
                            : const Color(0xFFF0A000),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        controller.isCommsConnected
                            ? '${isOwner ? 'Your' : 'Peer'} incident · ${controller.participantCount} active'
                            : 'Connecting to incident room',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFF68727D),
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _StatusPill(
            label: isOwner ? 'OWNER' : 'PEER',
            active: isOwner,
          ),
        ],
      ),
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({
    required this.icon,
    required this.title,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: const Color(0xFFF1F3F5),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 17, color: const Color(0xFF536274)),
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
        if (trailing != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F3F5),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              trailing!,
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

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label, required this.active});

  final String label;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final color = active ? const Color(0xFF318A4A) : const Color(0xFF536274);
    final background = active
        ? const Color(0xFFE6F4EA)
        : const Color(0xFFEAF1FF);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 9,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

class _NoticeBanner extends StatelessWidget {
  const _NoticeBanner({
    required this.icon,
    required this.message,
    required this.color,
    required this.background,
  });

  final IconData icon;
  final String message;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: color, fontSize: 11, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}

class _IncidentRoomPicker extends StatelessWidget {
  const _IncidentRoomPicker({required this.controller});

  final CommsController controller;

  void _openRoom(BuildContext context, IncidentCommsRoom room) {
    if (room.isOwner) {
      unawaited(controller.selectCommsRoom(room));
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (context) =>
          _PeerIncidentJoinSheet(room: room, controller: controller),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rooms = controller.incidentRooms;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Incident rooms',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Choose an incident to participate in',
                          style: TextStyle(
                            color: Color(0xFF858894),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: controller.isLoadingIncidentRooms
                        ? null
                        : controller.refreshIncidentRooms,
                    tooltip: 'Refresh my incidents',
                    icon: controller.isLoadingIncidentRooms
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF2F6FA),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.info_outline,
                      size: 18,
                      color: Color(0xFF536274),
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Acknowledge to join chat only. Choose En route to join chat and enable incident voice.',
                        style: TextStyle(
                          color: Color(0xFF536274),
                          fontSize: 12,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (controller.incidentRoomsError != null) ...[
          const SizedBox(height: 10),
          Text(
            controller.incidentRoomsError!,
            style: const TextStyle(color: Color(0xFFB3261E), fontSize: 12),
          ),
        ],
        if (controller.commsError != null) ...[
          const SizedBox(height: 10),
          Text(
            controller.commsError!,
            style: const TextStyle(color: Color(0xFFB3261E), fontSize: 12),
          ),
        ],
        const SizedBox(height: 14),
        if (rooms.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                const Icon(
                  Icons.forum_outlined,
                  size: 34,
                  color: Color(0xFF9AA0AA),
                ),
                const SizedBox(height: 10),
                Text(
                  controller.isLoadingIncidentRooms
                      ? 'Loading incident rooms…'
                      : 'No incident rooms available',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Your open incidents and nearby peer incidents will appear here.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0xFF858894), fontSize: 12),
                ),
              ],
            ),
          )
        else
          for (final room in rooms)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _IncidentRoomTile(
                room: room,
                isSelected:
                    controller.activeChannel?.incidentId == room.incidentId,
                isLoading:
                    controller.isSelectingIncidentRoom &&
                    controller.selectingIncidentId == room.incidentId,
                onTap: () => _openRoom(context, room),
              ),
            ),
      ],
    );
  }
}

class _PeerIncidentJoinSheet extends StatelessWidget {
  const _PeerIncidentJoinSheet({required this.room, required this.controller});

  final IncidentCommsRoom room;
  final CommsController controller;

  void _chooseResponse(BuildContext context, String status) {
    Navigator.of(context).pop();
    unawaited(_respond(status));
  }

  Future<void> _respond(String status) async {
    final joined = await controller.respondToIncident(
      incidentId: room.incidentId,
      status: status,
    );
    if (joined &&
        status == 'en_route' &&
        controller.activeChannel?.incidentId == room.incidentId) {
      await controller.joinIncidentVoice();
    }
  }

  Future<void> _openEnRouteRoom() async {
    await controller.selectCommsRoom(room);
    if (controller.activeChannel?.incidentId == room.incidentId &&
        controller.isIncidentRoomChatOpen) {
      await controller.joinIncidentVoice();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEnRoute = const {
      'en_route',
      'on_scene',
    }.contains(room.peerResponseStatus?.toLowerCase());
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            room.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          if (room.details.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              room.details,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Color(0xFF858894), fontSize: 12),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            isEnRoute
                ? 'Your en-route response includes chat and voice.'
                : 'Choose how you want to participate in this incident.',
            style: const TextStyle(color: Color(0xFF536274), fontSize: 13),
          ),
          const SizedBox(height: 18),
          if (isEnRoute)
            FilledButton.icon(
              onPressed: controller.isSelectingIncidentRoom
                  ? null
                  : () {
                      Navigator.of(context).pop();
                      unawaited(_openEnRouteRoom());
                    },
              icon: const Icon(Icons.forum_outlined),
              label: const Text('Open incident room'),
            )
          else ...[
            FilledButton.icon(
              onPressed: controller.isSelectingIncidentRoom
                  ? null
                  : () => _chooseResponse(context, 'en_route'),
              icon: const Icon(Icons.navigation_outlined),
              label: const Text('En route - chat and voice'),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFE6001A),
                foregroundColor: Colors.white,
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: controller.isSelectingIncidentRoom
                  ? null
                  : () => _chooseResponse(context, 'acknowledged'),
              icon: const Icon(Icons.check_circle_outline),
              label: const Text('Acknowledge - chat only'),
            ),
          ],
        ],
      ),
    );
  }
}

class _IncidentRoomTile extends StatelessWidget {
  const _IncidentRoomTile({
    required this.room,
    required this.isSelected,
    required this.isLoading,
    required this.onTap,
  });

  final IncidentCommsRoom room;
  final bool isSelected;
  final bool isLoading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final responseStatus = room.peerResponseStatus?.toLowerCase();

    return Card(
      elevation: 0,
      color: isSelected ? const Color(0xFFEAF4EC) : const Color(0xFFF8F9FA),
      margin: const EdgeInsets.only(top: 6),
      child: ListTile(
        leading: Icon(
          room.isOwner
              ? Icons.person_pin_circle_outlined
              : Icons.groups_outlined,
          color: room.isOwner
              ? const Color(0xFF318A4A)
              : const Color(0xFF536274),
        ),
        title: Text(
          room.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          [
            room.isOwner ? 'Your incident' : 'Peer incident',
            room.details,
            if (responseStatus != null) responseStatus.replaceAll('_', ' '),
            if (isSelected) 'Current room',
          ].where((part) => part.isNotEmpty).join(' · '),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: isLoading
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : isSelected
            ? const Icon(Icons.check_circle, color: Color(0xFF318A4A))
            : const Icon(Icons.chevron_right, color: Color(0xFF858894)),
        onTap: isLoading ? null : onTap,
      ),
    );
  }
}
