import 'package:flutter/material.dart';
import 'package:bantai_rider_app/domain/entities/pi_health_data.dart';

class ScanStatusWidget extends StatelessWidget {
  const ScanStatusWidget({
    super.key,
    required this.isPiOnline,
    required this.isPiChecking,
    required this.piHealth,
  });

  final bool isPiOnline;
  final bool isPiChecking;
  final PiHealthData? piHealth;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Hardware Status',
          style: TextStyle(
            color: Color(0xFF92939B),
            fontSize: 13,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 10),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            boxShadow: const [
              BoxShadow(
                color: Color(0x08000000),
                blurRadius: 8,
                offset: Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            children: [
              _StatusRow(
                title: 'BANTAI Pi connection',
                detail: isPiOnline
                    ? 'Connected to local network'
                    : isPiChecking
                    ? 'Checking local network connection'
                    : 'Connect phone to BANTAI Pi hotspot, then retry',
                status: isPiOnline
                    ? 'Online'
                    : isPiChecking
                    ? 'Checking'
                    : 'Offline',
                warning: !isPiOnline,
              ),
              _StatusRow(
                title: 'Camera service',
                detail: piHealth == null
                    ? 'Available after Pi connects'
                    : piHealth!.camerasRunning == null
                    ? '${piHealth!.pipelines} pipelines · ${piHealth!.recorders} recorders'
                    : piHealth!.camerasRunning!
                    ? '${piHealth!.pipelines} pipelines · ${piHealth!.recorders} recorders'
                    : 'Pi connected, but cameras are stopped',
                status: piHealth == null
                    ? 'Unknown'
                    : piHealth!.camerasRunning == false
                    ? 'Stopped'
                    : 'Available',
                warning: piHealth?.camerasRunning == false || piHealth == null,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StatusRow extends StatelessWidget {
  const _StatusRow({
    required this.title,
    required this.detail,
    required this.status,
    this.warning = false,
  });

  final String title;
  final String detail;
  final String status;
  final bool warning;

  @override
  Widget build(BuildContext context) {
    final color = warning ? const Color(0xFFE8A32A) : const Color(0xFF18BC61);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      detail,
                      style: const TextStyle(
                        color: Color(0xFF96979D),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: warning
                      ? const Color(0xFFFFF0D4)
                      : const Color(0xFFE2F9EA),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  child: Text(
                    '• $status',
                    style: TextStyle(
                      color: color,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
