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

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE3EAE6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: joined
                      ? const Color(0xFFE5F4EE)
                      : const Color(0xFFF1F5F3),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  Icons.graphic_eq_rounded,
                  color: joined
                      ? const Color(0xFF167C67)
                      : const Color(0xFF60736B),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Nearby social voice',
                      style: TextStyle(
                        color: Color(0xFF20252B),
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      status,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFF68727D),
                        fontSize: 11,
                        height: 1.25,
                      ),
                    ),
                  ],
                ),
              ),
              if (!joined) ...[
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: busy || !controller.canJoinVoice
                      ? null
                      : controller.joinVoiceCall,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF167C67),
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 40),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: busy
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.call_rounded, size: 16),
                  label: Text(
                    state == VoiceCallState.leaving
                        ? 'Leaving'
                        : state == VoiceCallState.joining
                        ? 'Joining'
                        : 'Join',
                  ),
                ),
              ],
            ],
          ),
          if (joined) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.fromLTRB(10, 4, 4, 4),
              decoration: BoxDecoration(
                color: const Color(0xFFF5F8F6),
                borderRadius: BorderRadius.circular(13),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      controller.voiceGeohash == null
                          ? 'Microphone ${controller.isVoiceMuted ? 'muted' : 'on'}'
                          : 'Area ${controller.voiceGeohash}',
                      style: const TextStyle(
                        color: Color(0xFF536274),
                        fontSize: 11,
                      ),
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
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(
                            controller.isVoiceMuted
                                ? Icons.mic_off_rounded
                                : Icons.mic_rounded,
                          ),
                  ),
                  const SizedBox(width: 4),
                  TextButton.icon(
                    onPressed: busy ? null : controller.leaveVoiceCall,
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFFB3261E),
                      padding: const EdgeInsets.symmetric(horizontal: 9),
                    ),
                    icon: const Icon(Icons.call_end_rounded, size: 17),
                    label: const Text('Leave'),
                  ),
                ],
              ),
            ),
            if (controller.voicePeerNames.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 7, left: 3),
                child: Text(
                  'Riders here: ${controller.voicePeerNames.take(3).join(', ')}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF7C8790),
                    fontSize: 10,
                  ),
                ),
              ),
          ],
          if (controller.voiceError != null) ...[
            const SizedBox(height: 8),
            _VoiceNotice(message: controller.voiceError!),
          ],
          if (controller.voicePresenceError != null) ...[
            const SizedBox(height: 6),
            _VoiceNotice(message: controller.voicePresenceError!),
          ],
        ],
      ),
    );
  }
}

class _VoiceNotice extends StatelessWidget {
  const _VoiceNotice({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF0EF),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        message,
        style: const TextStyle(
          color: Color(0xFFB3261E),
          fontSize: 11,
          height: 1.3,
        ),
      ),
    );
  }
}
