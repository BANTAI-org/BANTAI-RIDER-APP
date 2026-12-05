import 'package:flutter_test/flutter_test.dart';

import 'package:bantai_rider_app/domain/entities/ride_distance_snapshot.dart';

void main() {
  test('parses an active distance session', () {
    final snapshot = RideDistanceSnapshot.fromJson({
      'duty_status': 'on_duty',
      'session': {
        'distance_meters': 1250,
        'started_at': '2026-12-04T10:00:00.000Z',
      },
      'last_shift': null,
    });

    expect(snapshot.isOnDuty, isTrue);
    expect(snapshot.session?.distanceMeters, 1250);
    expect(
      snapshot.session?.startedAt,
      DateTime.parse('2026-12-04T10:00:00.000Z'),
    );
  });

  test('accepts an off-duty snapshot without an active session', () {
    final snapshot = RideDistanceSnapshot.fromJson({
      'duty_status': 'off_duty',
      'session': null,
      'last_shift': null,
    });

    expect(snapshot.isOnDuty, isFalse);
    expect(snapshot.session, isNull);
  });

  test('rejects malformed active session values', () {
    expect(
      () => RideDistanceSnapshot.fromJson({
        'duty_status': 'on_duty',
        'session': {'distance_meters': 'unknown', 'started_at': 'today'},
      }),
      throwsFormatException,
    );
  });
}
