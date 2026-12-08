import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../../../core/network/api_client.dart';
import '../../../data/services/location_service.dart';
import '../../../data/services/pi_recording_service.dart';
import '../../../domain/entities/incident_sos.dart';
import '../../../domain/repositories/sos_repository.dart';

class RideController extends ChangeNotifier {
  RideController(
    this._sosRepository, {
    LocationService? locationService,
    PiRecordingService? piRecordingService,
  }) : _locationService = locationService ?? LocationService(),
       _piRecordingService = piRecordingService ?? PiRecordingService();

  final SosRepository _sosRepository;
  final LocationService _locationService;
  final PiRecordingService _piRecordingService;

  bool _isLoading = false;
  String? _dashboardError;
  bool _isSosActive = false;
  bool _isSosSending = false;
  String? _sosError;
  bool _isSessionLive = false;
  bool _hasSessionCountdown = false;
  Duration _sessionRemaining = Duration.zero;
  Timer? _sessionTimer;
  Timer? _telemetryTimer;
  StreamSubscription<Position>? _positionSubscription;
  Future<void> _locationUpdateQueue = Future<void>.value();
  DateTime? _sessionStartedAt;
  DateTime? _lastPiLocationUpdateAt;
  int? _sessionDistanceMeters;
  String? _telemetryError;
  String? _locationError;
  String? _recordingError;
  String? _piLocationError;
  String? _piTokenError;
  bool _piRecordingStarted = false;
  bool _piRecordingMayBeActive = false;
  Future<void>? _piRecordingStartTask;
  bool _isDisposed = false;
  Duration _selectedDuration = Duration.zero;

  static const _telemetryRefreshInterval = Duration(seconds: 15);

  Duration get selectedDuration => _selectedDuration;

  void setSelectedDuration(Duration duration) {
    _selectedDuration = duration;
    notifyListeners();
    // TODO(backend): Persist selected duration preference.
  }

  bool get isLoading => _isLoading;
  String? get dashboardError => _dashboardError;
  String? get telemetryError => _locationError ?? _telemetryError;
  String? get recordingError =>
      _piTokenError ?? _piLocationError ?? _recordingError;
  bool get isSosActive => _isSosActive;
  bool get isSosSending => _isSosSending;
  String? get sosError => _sosError;
  bool get isSessionLive => _isSessionLive;
  String get sessionCountdown {
    if (!_hasSessionCountdown) return 'No end time set';
    final hours = _sessionRemaining.inHours.toString().padLeft(2, '0');
    final minutes = (_sessionRemaining.inMinutes % 60).toString().padLeft(
      2,
      '0',
    );
    final seconds = (_sessionRemaining.inSeconds % 60).toString().padLeft(
      2,
      '0',
    );
    return '$hours:$minutes:$seconds';
  }

  String get sessionDuration {
    final startedAt = _sessionStartedAt;
    if (!_isSessionLive || startedAt == null) return '';

    final elapsedSeconds = DateTime.now().difference(startedAt).inSeconds;
    final elapsed = elapsedSeconds < 0 ? 0 : elapsedSeconds;
    final hours = (elapsed ~/ 3600).toString().padLeft(2, '0');
    final minutes = ((elapsed % 3600) ~/ 60).toString().padLeft(2, '0');
    final seconds = (elapsed % 60).toString().padLeft(2, '0');
    return '$hours:$minutes:$seconds';
  }

  String get distanceTravelled {
    final distanceMeters = _sessionDistanceMeters;
    if (!_isSessionLive || distanceMeters == null) return '';
    return distanceMeters < 1000
        ? '$distanceMeters m'
        : '${(distanceMeters / 1000).toStringAsFixed(2)} km';
  }

  String get clipsRecorded => '';
  String get nearbyHelpCount => '';
  String get nearbyHelpDistance => '';
  String get nearestRider => '';
  String get nearbyService => '';

  Future<void> loadRideDashboard() async {
    _dashboardError = null;
    _setLoading(true);
    try {
      final shift = await _sosRepository.getShiftStatus();
      final isOnDuty =
          shift['on_duty'] == true || shift['duty_status'] == 'on_duty';
      final remainingSeconds = (shift['remaining_seconds'] as num?)?.toInt();
      _isSessionLive =
          isOnDuty && (remainingSeconds == null || remainingSeconds > 0);
      _hasSessionCountdown = remainingSeconds != null;
      _sessionRemaining = remainingSeconds != null && remainingSeconds > 0
          ? Duration(seconds: remainingSeconds)
          : Duration.zero;
      if (_isSessionLive) {
        _startSessionTimer();
        _startSessionTelemetry();
        await _ensurePiRecording();
        await _refreshTelemetry();
      } else {
        _sessionTimer?.cancel();
        _stopSessionTelemetry();
        await _stopPiRecording();
      }
    } on ApiException catch (error) {
      _dashboardError =
          'Could not load ride status (${error.statusCode}): ${error.message}';
    } catch (error) {
      _dashboardError = 'Could not load ride status: $error';
    } finally {
      _setLoading(false);
    }
  }

  Future<void> refreshDashboard() => loadRideDashboard();

  void _startSessionTelemetry() {
    _telemetryTimer ??= Timer.periodic(_telemetryRefreshInterval, (_) {
      unawaited(_refreshTelemetry());
    });
    unawaited(_startLocationUpdates());
    unawaited(_ensurePiRecording());
  }

  Future<void> _refreshTelemetry() async {
    if (!_isSessionLive || _isDisposed) return;

    await _ensurePiRecording();
    try {
      final snapshot = await _sosRepository.getDistanceTelemetry();
      if (!_isSessionLive || _isDisposed) return;

      final session = snapshot.isOnDuty ? snapshot.session : null;
      _sessionStartedAt = session?.startedAt;
      _sessionDistanceMeters = session?.distanceMeters;
      _telemetryError = session == null
          ? 'Waiting for GPS updates from this session.'
          : null;
    } on ApiException catch (error) {
      _telemetryError =
          'Could not load ride telemetry (${error.statusCode}): ${error.message}';
    } catch (error) {
      _telemetryError = 'Could not load ride telemetry: $error';
    } finally {
      if (_isSessionLive && !_isDisposed) {
        await _refreshPiSessionToken();
      }
      if (!_isDisposed) notifyListeners();
    }
  }

  Future<void> _refreshPiSessionToken() async {
    try {
      await _piRecordingService.refreshSessionToken();
      _piTokenError = null;
    } catch (error) {
      _piTokenError = 'Could not refresh Pi session authentication: $error';
    }
  }

  Future<void> _startLocationUpdates() async {
    if (!_isSessionLive || _isDisposed || _positionSubscription != null) {
      return;
    }

    try {
      await _ensurePiRecording();
      if (!_isSessionLive || _isDisposed) return;
      final position = await _locationService.currentPosition();
      if (!_isSessionLive || _isDisposed) return;
      if (position == null) {
        _locationError =
            'Enable location services and permissions to track ride distance.';
        notifyListeners();
        return;
      }

      _locationError = null;
      _queueLocationUpdate(position);
      _positionSubscription = _locationService.positionStream().listen(
        _queueLocationUpdate,
        onError: (Object error) {
          if (_isDisposed || !_isSessionLive) return;
          _locationError = 'GPS updates failed: $error';
          notifyListeners();
        },
      );
    } catch (error) {
      if (_isDisposed || !_isSessionLive) return;
      _locationError = 'Could not start GPS tracking: $error';
      notifyListeners();
    }
  }

  void _queueLocationUpdate(Position position) {
    _locationUpdateQueue = _locationUpdateQueue.then((_) async {
      if (!_isSessionLive || _isDisposed) return;
      try {
        await _sosRepository.updateDriverLocation(
          latitude: position.latitude,
          longitude: position.longitude,
          accuracyMeters: position.accuracy,
        );
      } on ApiException catch (error) {
        _locationError =
            'Could not send GPS update (${error.statusCode}): ${error.message}';
        if (!_isDisposed) notifyListeners();
      } catch (error) {
        _locationError = 'Could not send GPS update: $error';
        if (!_isDisposed) notifyListeners();
      }
      await _updatePiSessionLocation(position);
    });
  }

  Future<void> _updatePiSessionLocation(Position position) async {
    final now = DateTime.now();
    final lastUpdate = _lastPiLocationUpdateAt;
    if (lastUpdate != null &&
        now.difference(lastUpdate) < _telemetryRefreshInterval) {
      return;
    }
    _lastPiLocationUpdateAt = now;
    try {
      await _piRecordingService.updateSessionLocation(
        latitude: position.latitude,
        longitude: position.longitude,
      );
      _piLocationError = null;
    } catch (error) {
      _piLocationError = 'Could not send GPS location to Pi: $error';
      if (!_isDisposed) notifyListeners();
    }
  }

  void _stopSessionTelemetry() {
    _telemetryTimer?.cancel();
    _telemetryTimer = null;
    final subscription = _positionSubscription;
    _positionSubscription = null;
    if (subscription != null) unawaited(subscription.cancel());
    _sessionStartedAt = null;
    _sessionDistanceMeters = null;
    _lastPiLocationUpdateAt = null;
    _telemetryError = null;
    _locationError = null;
  }

  /// Sends a manual SOS incident report. Returns true if the server accepted it.
  Future<bool> triggerManualSos() async {
    if (_isSosSending || _isSosActive) return false;

    _isSosSending = true;
    _sosError = null;
    notifyListeners();
    try {
      final position = await _locationService.currentPosition();
      if (position == null) {
        _sosError = 'Could not get your location. Check GPS and permissions.';
        return false;
      }

      await _sosRepository.createManualSos(
        latitude: position.latitude,
        longitude: position.longitude,
        threatType: ThreatType.other,
        threatCategory: ThreatCategory.assist,
        triggerSource: TriggerSource.manualSos,
      );
      _isSosActive = true;
      return true;
    } on ApiException catch (error) {
      _sosError = 'SOS failed (${error.statusCode}): ${error.message}';
      return false;
    } catch (error) {
      _sosError = 'SOS failed before reaching the server: $error';
      return false;
    } finally {
      _isSosSending = false;
      notifyListeners();
    }
  }

  Future<bool> clearManualSos() async {
    // TODO(backend): No cancel/resolve endpoint yet. This only resets the app
    // state, so the command center still sees the incident as open.
    _isSosActive = false;
    notifyListeners();
    return true;
  }

  Future<void> startSession({Duration? duration}) async {
    final selected = duration ?? _selectedDuration;
    if (selected <= Duration.zero) return;

    _setLoading(true);
    _sosError = null;
    try {
      await _sosRepository.changeDuty(
        dutyStatus: 'on_duty',
        shiftHours: selected.inHours + (selected.inMinutes % 60 == 0 ? 0 : 1),
      );
      _isSessionLive = true;
      _hasSessionCountdown = true;
      _sessionRemaining = selected;
      _startSessionTimer();
      _startSessionTelemetry();
      await _refreshTelemetry();
    } on ApiException catch (error) {
      _sosError =
          'Could not start session (${error.statusCode}): ${error.message}';
    } finally {
      _setLoading(false);
    }
  }

  Future<void> endSession() async {
    _setLoading(true);
    _sosError = null;
    try {
      await _sosRepository.changeDuty(dutyStatus: 'off_duty');
      _isSessionLive = false;
      _hasSessionCountdown = false;
      _sessionRemaining = Duration.zero;
      _sessionTimer?.cancel();
      _stopSessionTelemetry();
      await _stopPiRecording();
    } on ApiException catch (error) {
      _sosError =
          'Could not end session (${error.statusCode}): ${error.message}';
    } finally {
      _setLoading(false);
    }
  }

  void _startSessionTimer() {
    _sessionTimer?.cancel();
    if (!_isSessionLive || !_hasSessionCountdown) return;

    _sessionTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_sessionRemaining <= Duration.zero) {
        _sessionTimer?.cancel();
        _isSessionLive = false;
        _hasSessionCountdown = false;
        _stopSessionTelemetry();
        unawaited(_stopPiRecording());
      } else {
        _sessionRemaining -= const Duration(seconds: 1);
      }
      notifyListeners();
    });
  }

  @override
  void dispose() {
    _isDisposed = true;
    _sessionTimer?.cancel();
    _stopSessionTelemetry();
    _piRecordingService.dispose();
    super.dispose();
  }

  Future<void> _ensurePiRecording() async {
    if (!_isSessionLive || _isDisposed || _piRecordingStarted) return;

    final activeTask = _piRecordingStartTask;
    if (activeTask != null) {
      await activeTask;
      return;
    }

    _piRecordingMayBeActive = true;
    final task = _startPiRecording();
    _piRecordingStartTask = task;
    try {
      await task;
    } finally {
      if (identical(_piRecordingStartTask, task)) {
        _piRecordingStartTask = null;
      }
    }
  }

  Future<void> _startPiRecording() async {
    try {
      await _piRecordingService.startRecording();
      _piRecordingStarted = true;
      _recordingError = null;
      _piLocationError = null;
      _piTokenError = null;
    } catch (error) {
      _recordingError = 'Could not start Pi footage recording: $error';
    } finally {
      if (!_isDisposed) notifyListeners();
    }
  }

  Future<void> _stopPiRecording() async {
    final startTask = _piRecordingStartTask;
    if (startTask != null) await startTask;
    if (!_piRecordingMayBeActive || _isDisposed) return;

    try {
      await _piRecordingService.stopRecording();
      _piRecordingStarted = false;
      _piRecordingMayBeActive = false;
      _recordingError = null;
      _piLocationError = null;
      _piTokenError = null;
    } catch (error) {
      _recordingError = 'Could not stop Pi footage recording: $error';
    } finally {
      if (!_isDisposed) notifyListeners();
    }
  }

  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }
}
