class RideDistanceSnapshot {
  const RideDistanceSnapshot({required this.isOnDuty, this.session});

  factory RideDistanceSnapshot.fromJson(Map<String, dynamic> json) {
    final dutyStatus = json['duty_status'];
    if (dutyStatus != 'on_duty' && dutyStatus != 'off_duty') {
      throw const FormatException('Invalid ride distance duty status');
    }

    final sessionJson = json['session'];
    if (sessionJson == null) {
      return RideDistanceSnapshot(isOnDuty: dutyStatus == 'on_duty');
    }
    if (sessionJson is! Map<String, dynamic>) {
      throw const FormatException('Invalid ride distance session');
    }

    final distanceMeters = sessionJson['distance_meters'];
    final startedAt = sessionJson['started_at'];
    if (distanceMeters is! num || startedAt is! String) {
      throw const FormatException('Invalid ride distance session values');
    }

    return RideDistanceSnapshot(
      isOnDuty: dutyStatus == 'on_duty',
      session: RideDistanceSession(
        distanceMeters: distanceMeters.round(),
        startedAt: DateTime.parse(startedAt),
      ),
    );
  }

  final bool isOnDuty;
  final RideDistanceSession? session;
}

class RideDistanceSession {
  const RideDistanceSession({
    required this.distanceMeters,
    required this.startedAt,
  });

  final int distanceMeters;
  final DateTime startedAt;
}
