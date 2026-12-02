import 'package:flutter_test/flutter_test.dart';

import 'package:bantai_rider_app/features/home/models/pi_health_data.dart';

void main() {
  test('parses the Pi server health payload', () {
    final health = PiHealthData.fromJson({
      'status': 'healthy',
      'dual_cameras': true,
      'cameras_running': true,
      'pipelines': 2,
      'recorders': 1,
      'rolling': true,
    });

    expect(health.status, 'healthy');
    expect(health.dualCameras, isTrue);
    expect(health.camerasRunning, isTrue);
    expect(health.pipelines, 2);
    expect(health.recorders, 1);
    expect(health.rolling, isTrue);
  });

  test('accepts payloads from older servers without cameras_running', () {
    final health = PiHealthData.fromJson({
      'status': 'healthy',
      'dual_cameras': true,
      'pipelines': 2,
      'recorders': 0,
      'rolling': false,
    });

    expect(health.camerasRunning, isNull);
  });

  test('rejects malformed health payloads', () {
    expect(
      () => PiHealthData.fromJson({'status': 'healthy'}),
      throwsFormatException,
    );
  });
}
