import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';

import 'package:bantai_rider_app/core/network/api_client.dart';
import 'package:bantai_rider_app/data/services/location_service.dart';
import 'package:bantai_rider_app/data/services/pi_recording_service.dart';
import 'package:bantai_rider_app/domain/entities/incident_sos.dart';
import 'package:bantai_rider_app/domain/entities/open_incident.dart';
import 'package:bantai_rider_app/domain/entities/ride_distance_snapshot.dart';
import 'package:bantai_rider_app/domain/repositories/sos_repository.dart';
import 'package:bantai_rider_app/features/home/controllers/ride_controller.dart';

void main() {
  test('loads live distance telemetry for an on-duty shift', () async {
    final locationService = _UnavailableLocationService();
    final piRecordingService = _FakePiRecordingService();
    final controller = RideController(
      _FakeSosRepository(
        shiftStatus: {'on_duty': true, 'remaining_seconds': 3600},
        distanceSnapshot: RideDistanceSnapshot(
          isOnDuty: true,
          session: RideDistanceSession(
            distanceMeters: 1250,
            startedAt: DateTime.now().subtract(const Duration(minutes: 2)),
          ),
        ),
      ),
      locationService: locationService,
      piRecordingService: piRecordingService,
    );
    addTearDown(controller.dispose);

    await controller.loadRideDashboard();

    expect(controller.isSessionLive, isTrue);
    expect(controller.sessionCountdown, '01:00:00');
    expect(controller.sessionDuration, startsWith('00:02:'));
    expect(controller.distanceTravelled, '1.25 km');
    expect(controller.telemetryError, contains('Enable location services'));
    expect(locationService.positionRequests, 1);
    expect(piRecordingService.startRequests, 1);
    expect(controller.isLoading, isFalse);
  });

  test('does not request telemetry when the rider is off duty', () async {
    final repository = _FakeSosRepository(
      shiftStatus: {'on_duty': false, 'remaining_seconds': null},
    );
    final locationService = _UnavailableLocationService();
    final piRecordingService = _FakePiRecordingService();
    final controller = RideController(
      repository,
      locationService: locationService,
      piRecordingService: piRecordingService,
    );
    addTearDown(controller.dispose);

    await controller.loadRideDashboard();

    expect(controller.isSessionLive, isFalse);
    expect(controller.sessionDuration, isEmpty);
    expect(repository.distanceTelemetryRequests, 0);
    expect(locationService.positionRequests, 0);
    expect(piRecordingService.startRequests, 0);
  });

  test('starts telemetry after successfully starting a session', () async {
    final repository = _FakeSosRepository(
      distanceSnapshot: RideDistanceSnapshot(
        isOnDuty: true,
        session: RideDistanceSession(
          distanceMeters: 0,
          startedAt: DateTime.now(),
        ),
      ),
    );
    final locationService = _UnavailableLocationService();
    final piRecordingService = _FakePiRecordingService();
    final controller = RideController(
      repository,
      locationService: locationService,
      piRecordingService: piRecordingService,
    );
    addTearDown(controller.dispose);

    await controller.startSession(duration: const Duration(hours: 8));

    expect(controller.isSessionLive, isTrue);
    expect(repository.lastDutyStatus, 'on_duty');
    expect(repository.distanceTelemetryRequests, 1);
    expect(locationService.positionRequests, 1);
    expect(piRecordingService.startRequests, 1);
    expect(piRecordingService.tokenRefreshRequests, 1);
    expect(controller.distanceTravelled, '0 m');

    await controller.endSession();
    expect(piRecordingService.stopRequests, 1);
  });

  test('forwards active-session GPS coordinates to the Pi', () async {
    final locationService = _FixedLocationService();
    final piRecordingService = _FakePiRecordingService();
    final controller = RideController(
      _FakeSosRepository(),
      locationService: locationService,
      piRecordingService: piRecordingService,
    );
    addTearDown(controller.dispose);

    await controller.startSession(duration: const Duration(hours: 8));
    await Future<void>.delayed(const Duration(milliseconds: 10));

    expect(piRecordingService.locations, [(14.5, 121.0)]);
  });

  test(
    'reports Pi recording failures without cancelling the session',
    () async {
      final piRecordingService = _FakePiRecordingService(
        startError: StateError('Pi unavailable'),
      );
      final controller = RideController(
        _FakeSosRepository(),
        locationService: _UnavailableLocationService(),
        piRecordingService: piRecordingService,
      );
      addTearDown(controller.dispose);

      await controller.startSession(duration: const Duration(hours: 8));

      expect(controller.isSessionLive, isTrue);
      expect(
        controller.recordingError,
        contains('Could not start Pi footage recording'),
      );
    },
  );

  test('exposes dashboard failures separately from SOS errors', () async {
    final repository = _FakeSosRepository(
      shiftError: const ApiException(503, 'Unavailable'),
    );
    final controller = RideController(
      repository,
      locationService: _UnavailableLocationService(),
      piRecordingService: _FakePiRecordingService(),
    );
    addTearDown(controller.dispose);

    await controller.loadRideDashboard();

    expect(
      controller.dashboardError,
      'Could not load ride status (503): Unavailable',
    );
    expect(controller.sosError, isNull);
    expect(controller.isLoading, isFalse);
  });
}

class _FakeSosRepository implements SosRepository {
  _FakeSosRepository({
    this.shiftStatus = const {},
    this.distanceSnapshot = const RideDistanceSnapshot(isOnDuty: false),
    this.shiftError,
  });

  final Map<String, dynamic> shiftStatus;
  final RideDistanceSnapshot distanceSnapshot;
  final Object? shiftError;
  int distanceTelemetryRequests = 0;
  String? lastDutyStatus;

  @override
  Future<String> createManualSos({
    required double latitude,
    required double longitude,
    required ThreatType threatType,
    required ThreatCategory threatCategory,
    required TriggerSource triggerSource,
  }) async => 'incident-id';

  @override
  Future<void> cancelIncident(String incidentId) async {}

  @override
  Future<void> changeDuty({required String dutyStatus, int? shiftHours}) async {
    lastDutyStatus = dutyStatus;
  }

  @override
  Future<RideDistanceSnapshot> getDistanceTelemetry() async {
    distanceTelemetryRequests++;
    return distanceSnapshot;
  }

  @override
  Future<List<OpenIncident>> getOpenIncidents() async => const [];

  @override
  Future<Map<String, dynamic>> getShiftStatus() async {
    final failure = shiftError;
    if (failure != null) throw failure;
    return shiftStatus;
  }

  @override
  Future<void> updateDriverLocation({
    required double latitude,
    required double longitude,
    double? accuracyMeters,
  }) async {}
}

class _UnavailableLocationService extends LocationService {
  int positionRequests = 0;

  @override
  Future<Position?> currentPosition() async {
    positionRequests++;
    return null;
  }
}

class _FixedLocationService extends LocationService {
  final _position = Position(
    latitude: 14.5,
    longitude: 121.0,
    timestamp: DateTime.now(),
    accuracy: 3,
    altitude: 0,
    altitudeAccuracy: 1,
    heading: 0,
    headingAccuracy: 1,
    speed: 0,
    speedAccuracy: 1,
  );

  @override
  Future<Position?> currentPosition() async => _position;

  @override
  Stream<Position> positionStream() => const Stream.empty();
}

class _FakePiRecordingService extends PiRecordingService {
  _FakePiRecordingService({this.startError});

  final Object? startError;
  int startRequests = 0;
  int stopRequests = 0;
  int tokenRefreshRequests = 0;
  final locations = <(double, double)>[];

  @override
  Future<void> startRecording() async {
    startRequests++;
    final error = startError;
    if (error != null) throw error;
  }

  @override
  Future<void> stopRecording() async {
    stopRequests++;
  }

  @override
  Future<void> refreshSessionToken() async {
    tokenRefreshRequests++;
  }

  @override
  Future<void> updateSessionLocation({
    required double latitude,
    required double longitude,
  }) async {
    locations.add((latitude, longitude));
  }

  @override
  void dispose() {}
}
