import 'package:flutter/material.dart';

class RescueDispatchBanner extends StatelessWidget {
  const RescueDispatchBanner({
    super.key,
    required this.message,
    required this.voiceConnected,
    required this.voiceJoining,
    required this.voiceError,
    required this.voiceStatus,
    required this.micMuted,
    required this.micQueued,
    required this.canRequestMic,
    required this.micBusy,
    required this.onConnectVoice,
    required this.onToggleMic,
  });

  final String message;
  final bool voiceConnected;
  final bool voiceJoining;
  final String? voiceError;
  final String voiceStatus;
  final bool micMuted;
  final bool micQueued;
  final bool canRequestMic;
  final bool micBusy;
  final VoidCallback onConnectVoice;
  final VoidCallback onToggleMic;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      decoration: BoxDecoration(
        color: const Color(0xFFFF3B38),
        borderRadius: BorderRadius.circular(17),
        boxShadow: const [
          BoxShadow(
            color: Color(0x35FF3B38),
            blurRadius: 10,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.emergency_rounded, color: Colors.white, size: 22),
              SizedBox(width: 10),
              Text(
                'Live incident status',
                style: TextStyle(color: Colors.white, fontSize: 13),
              ),
              Spacer(),
              Icon(
                Icons.notifications_active_outlined,
                color: Colors.white,
                size: 25,
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            message,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.w700,
              height: 1.15,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            voiceConnected
                ? 'Responder voice connected. Audio uses your phone or connected audio device.'
                : voiceError ?? voiceStatus,
            style: const TextStyle(color: Colors.white, fontSize: 12),
          ),
          const SizedBox(height: 12),
          if (voiceConnected)
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: micBusy ? null : onToggleMic,
                icon: micBusy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(
                        micMuted ? Icons.mic_off_rounded : Icons.mic_rounded,
                      ),
                label: Text(
                  micQueued
                      ? canRequestMic
                            ? 'Request microphone again'
                            : 'Microphone request queued'
                      : micMuted
                      ? 'Request microphone'
                      : 'Mute microphone',
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white70),
                ),
              ),
            )
          else
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: voiceJoining ? null : onConnectVoice,
                icon: voiceJoining
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.headset_mic_rounded),
                label: Text(
                  voiceJoining
                      ? 'Connecting responder voice...'
                      : 'Connect responder voice',
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white70),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
