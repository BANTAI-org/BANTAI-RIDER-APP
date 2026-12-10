import 'package:flutter/material.dart';

import '../controllers/comms_controller.dart';

class SocialVoicePanel extends StatelessWidget {
  const SocialVoicePanel({super.key, required this.controller});

  final CommsController controller;

  @override
  Widget build(BuildContext context) {
    final state = controller.voiceCallState;
    final joined = state == VoiceCallState.joined;
    final busy =
        state == VoiceCallState.joining || state == VoiceCallState.leaving;
    final status = joined
        ? '${controller.voicePeerCount} other rider${controller.voicePeerCount == 1 ? '' : 's'} nearby'
        : controller.canJoinVoice
        ? 'Join nearby riders in an audio-only room'
        : 'Waiting for your location';

    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.graphic_eq, color: Color(0xFF318A4A)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Nearby social voice',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        status,
                        style: const TextStyle(
                          color: Color(0xFF858894),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                if (!joined)
                  FilledButton.tonalIcon(
                    onPressed: busy || !controller.canJoinVoice
                        ? null
                        : controller.joinVoiceCall,
                    icon: busy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.call, size: 18),
                    label: Text(
                      state == VoiceCallState.leaving
                          ? 'Leaving'
                          : state == VoiceCallState.joining
                          ? 'Joining'
                          : 'Join',
                    ),
                  ),
              ],
            ),
            if (joined) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      controller.voiceGeohash == null
                          ? 'Microphone ${controller.isVoiceMuted ? 'muted' : 'on'}'
                          : 'Area ${controller.voiceGeohash}',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  IconButton.filledTonal(
                    tooltip: controller.isVoiceMuted
                        ? 'Unmute microphone'
                        : 'Mute microphone',
                    onPressed: controller.isVoiceActionInProgress
                        ? null
                        : controller.toggleVoiceMute,
                    icon: controller.isVoiceActionInProgress
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(
                            controller.isVoiceMuted ? Icons.mic_off : Icons.mic,
                          ),
                  ),
                  const SizedBox(width: 6),
                  OutlinedButton.icon(
                    onPressed: controller.leaveVoiceCall,
                    icon: const Icon(Icons.call_end),
                    label: const Text('Leave'),
                  ),
                ],
              ),
              if (controller.voicePeerNames.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    'Joined after you: ${controller.voicePeerNames.take(3).join(', ')}',
                    style: const TextStyle(
                      color: Color(0xFF858894),
                      fontSize: 11,
                    ),
                  ),
                ),
            ],
            if (controller.voiceError != null) ...[
              const SizedBox(height: 6),
              Text(
                controller.voiceError!,
                style: const TextStyle(color: Color(0xFFB3261E), fontSize: 12),
              ),
            ],
            if (controller.voicePresenceError != null) ...[
              const SizedBox(height: 6),
              Text(
                controller.voicePresenceError!,
                style: const TextStyle(color: Color(0xFFB3261E), fontSize: 12),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
