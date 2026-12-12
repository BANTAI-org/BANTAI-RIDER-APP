import 'package:flutter/material.dart';

import '../controllers/rescue_controller.dart';
import 'rescue_announcement_log.dart';
import 'rescue_dispatch_banner.dart';
import 'rescue_responder_card.dart';

class ActiveRescueWidget extends StatelessWidget {
  const ActiveRescueWidget({super.key, required this.controller});

  final RescueController controller;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        if (controller.openIncidents.length > 1) ...[
          const Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Your active cases',
              style: TextStyle(
                color: Color(0xFF96979C),
                fontSize: 14,
                letterSpacing: 1.1,
              ),
            ),
          ),
          const SizedBox(height: 10),
          for (final incident in controller.openIncidents)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () => controller.selectIncident(incident.id),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: incident.id == controller.activeIncidentId
                        ? Colors.white
                        : const Color(0xFF34343A),
                    backgroundColor: incident.id == controller.activeIncidentId
                        ? const Color(0xFFFF3B38)
                        : Colors.white,
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                  ),
                  child: Text(
                    'Case ${incident.id.substring(0, incident.id.length < 8 ? incident.id.length : 8)} · ${incident.status.replaceAll('_', ' ')}',
                  ),
                ),
              ),
            ),
          const SizedBox(height: 12),
        ],
        RescueDispatchBanner(
          message: controller.dispatchedMessage,
          voiceConnected: controller.isVoiceConnected,
          voiceJoining: controller.isVoiceJoining,
          voiceError: controller.voiceError,
          voiceStatus: controller.voiceStatus,
          micMuted: controller.isMicMuted,
          micQueued: controller.isMicQueued,
          canRequestMic: controller.canRequestMicrophone,
          micBusy: controller.isMicActionInProgress,
          onConnectVoice: controller.connectIncidentVoice,
          onToggleMic: controller.toggleIncidentMicrophone,
        ),
        const SizedBox(height: 20),
        if (controller.activeUnit.isNotEmpty)
          RescueResponderCard(
            name: controller.activeUnit,
            details: controller.activeUnitDetails,
            distance: controller.activeUnitDistance,
            status: 'Live responder tracking',
            color: const Color(0xFFFF3B38),
            icon: Icons.local_hospital_rounded,
          )
        else
          const Text(
            'Waiting for live responder tracking.',
            style: TextStyle(color: Color(0xFF96979C), fontSize: 13),
          ),
        const SizedBox(height: 22),
        const Align(
          alignment: Alignment.centerLeft,
          child: Text(
            'Incident updates',
            style: TextStyle(
              color: Color(0xFF96979C),
              fontSize: 14,
              letterSpacing: 1.1,
            ),
          ),
        ),
        const SizedBox(height: 12),
        RescueAnnouncementLog(announcements: controller.announcements),
        const SizedBox(height: 18),
        if (controller.canClearRescue)
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: controller.isLoading ? null : controller.clearRescue,
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFFFF3B38),
                backgroundColor: Colors.white,
                side: BorderSide.none,
                padding: const EdgeInsets.symmetric(vertical: 17),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: const Text(
                "I'm safe - stand down responders",
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
            ),
          ),
      ],
    );
  }
}
