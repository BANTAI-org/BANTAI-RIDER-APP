import 'package:flutter/material.dart';

class RescueSafeWidget extends StatelessWidget {
  const RescueSafeWidget({
    super.key,
    required this.isSendingSos,
    required this.onManualSos,
  });

  final bool isSendingSos;
  final VoidCallback onManualSos;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(24, 42, 24, 32),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 14,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFFE8F5E9),
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.check_circle_outline,
                  color: Color(0xFF48A923),
                  size: 18,
                ),
                SizedBox(width: 6),
                Text(
                  'No accident detected',
                  style: TextStyle(
                    color: Color(0xFF48A923),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          const Icon(
            Icons.verified_user_rounded,
            color: Color(0xFF48A923),
            size: 56,
          ),
          const SizedBox(height: 24),
          const Text(
            "You're riding safe",
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          const Text(
            'This screen automatically activates\nwhen a crash is detected.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Color(0xFF96979C),
              fontSize: 14,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF8E1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Row(
              children: [
                Icon(Icons.info_outline, color: Color(0xFFFFA000), size: 20),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Incident updates can be spoken through your phone. Responder voice connects when an incident channel is available.',
                    style: TextStyle(
                      color: Color(0xFF795548),
                      fontSize: 12,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            height: 54,
            child: FilledButton.icon(
              onPressed: isSendingSos ? null : onManualSos,
              icon: isSendingSos
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.sos_rounded),
              label: Text(
                isSendingSos ? 'Sending SOS...' : 'Send Emergency SOS',
              ),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFE6001A),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                textStyle: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Shares your current location and alerts responders.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Color(0xFF96979C), fontSize: 12),
          ),
        ],
      ),
    );
  }
}
