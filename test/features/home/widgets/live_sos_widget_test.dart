import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bantai_rider_app/domain/entities/pi_health_data.dart';
import 'package:bantai_rider_app/features/home/widgets/live_sos_widget.dart';

void main() {
  testWidgets('shows the Pi health state reported by its health endpoint', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: LiveSosWidget(
            isSosActive: false,
            isPiOnline: true,
            piHealth: PiHealthData(
              status: 'healthy',
              dualCameras: true,
              pipelines: 2,
              recorders: 2,
              rolling: true,
              camerasRunning: true,
            ),
          ),
        ),
      ),
    );

    expect(find.text('CONNECTED'), findsOneWidget);
    expect(find.textContaining('rolling recording active'), findsOneWidget);
  });

  testWidgets('does not imply the Pi is online when its health check fails', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: LiveSosWidget(isSosActive: false, isPiOnline: false),
        ),
      ),
    );

    expect(find.text('OFFLINE'), findsOneWidget);
    expect(
      find.text('The Pi is not reachable on the provisioned local network.'),
      findsOneWidget,
    );
  });
}
