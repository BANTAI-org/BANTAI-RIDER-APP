import 'package:flutter/material.dart';

import '../../../domain/entities/pi_health_data.dart';

class LiveSosWidget extends StatelessWidget {
  const LiveSosWidget({
    super.key,
    required this.isSosActive,
    this.isSosSending = false,
    this.sosError,
    this.isPiOnline = false,
    this.isPiChecking = false,
    this.piHealth,
    this.onManualSos,
  });

  final bool isSosActive;
  final bool isSosSending;
  final String? sosError;
  final bool isPiOnline;
  final bool isPiChecking;
  final PiHealthData? piHealth;
  final VoidCallback? onManualSos;

  @override
  Widget build(BuildContext context) {
    final isPiHealthy = isPiOnline && piHealth?.status == 'healthy';
    final statusLabel = isPiChecking && !isPiOnline
        ? 'CHECKING'
        : isPiHealthy
        ? 'CONNECTED'
        : isPiOnline
        ? 'DEGRADED'
        : 'OFFLINE';
    final statusColor = isPiHealthy
        ? const Color(0xFF25A65A)
        : isPiOnline
        ? const Color(0xFFB05A00)
        : const Color(0xFF85858B);
    final statusMessage = isPiOnline
        ? piHealth?.status == 'healthy'
              ? piHealth!.rolling
                    ? 'Reachable on the provisioned local network · rolling recording active.'
                    : 'Reachable on the provisioned local network · rolling recording off.'
              : 'The Pi responded with status ${piHealth?.status ?? 'unknown'}.'
        : isPiChecking
        ? 'Checking the Pi connection on the provisioned local network.'
        : 'The Pi is not reachable on the provisioned local network.';

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      elevation: 2,
      shadowColor: const Color(0x18000000),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
        child: Column(
          children: [
            Row(
              children: [
                const Icon(
                  Icons.camera_alt_outlined,
                  color: Color(0xFF46474D),
                  size: 22,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Flexible(
                            child: Text(
                              'BANTAI Pi Connection',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          _PiStatusBadge(
                            label: statusLabel,
                            color: statusColor,
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        statusMessage,
                        style: const TextStyle(
                          color: Color(0xFF8C8D93),
                          fontSize: 11,
                          height: 1.25,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              height: 66,
              child: ElevatedButton.icon(
                onPressed: isSosSending ? null : onManualSos,
                icon: isSosSending
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Colors.white,
                        ),
                      )
                    : Icon(
                        isSosActive ? Icons.close : Icons.warning_rounded,
                        size: 22,
                      ),
                label: Text(
                  isSosSending
                      ? isSosActive
                            ? 'Cancelling rescue...'
                            : 'Sending SOS...'
                      : isSosActive
                      ? 'Stand down responders'
                      : 'Send Emergency SOS',
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: isSosActive
                      ? Colors.white
                      : const Color(0xFFFF3B38),
                  foregroundColor: isSosActive
                      ? const Color(0xFFE60012)
                      : Colors.white,
                  elevation: isSosActive ? 0 : 4,
                  shadowColor: const Color(0x55FF3B38),
                  side: isSosActive
                      ? const BorderSide(color: Color(0xFFE60012))
                      : BorderSide.none,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            if (sosError != null) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  sosError!,
                  style: const TextStyle(
                    color: Color(0xFFE60012),
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PiStatusBadge extends StatelessWidget {
  const _PiStatusBadge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 8,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}
