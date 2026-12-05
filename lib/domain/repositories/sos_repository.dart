import '../entities/incident_sos.dart';
import '../entities/ride_distance_snapshot.dart';

abstract class SosRepository {
  Future<String> createManualSos({
    required double latitude,
    required double longitude,
    required ThreatType threatType,
    required ThreatCategory threatCategory,
    required TriggerSource triggerSource,
  });

  Future<Map<String, dynamic>> getShiftStatus();

  Future<RideDistanceSnapshot> getDistanceTelemetry();

  Future<void> updateDriverLocation({
    required double latitude,
    required double longitude,
    double? accuracyMeters,
  });

  Future<void> changeDuty({
    required String dutyStatus,
    int? shiftHours,
  });
}
