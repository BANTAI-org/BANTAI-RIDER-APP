import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';

import '../../../core/storage/auth_token_storage.dart';
import '../../../data/services/rescue_sockets.dart';
import '../../../domain/repositories/sos_repository.dart';

class RescueController extends ChangeNotifier {
  RescueController(
    this._sosRepository, {
    RescueSocketService? socketService,
    AuthTokenStorage? tokenStorage,
  }) : _socketService = socketService ?? RescueSocketService(),
       _ownsSocketService = socketService == null,
       _tokenStorage = tokenStorage ?? AuthTokenStorage();

  final SosRepository _sosRepository;
  final RescueSocketService _socketService;
  final bool _ownsSocketService;
  final AuthTokenStorage _tokenStorage;

  bool _isLoading = false;
  bool _isRescueActive = false;
  bool _isInitialized = false;
  bool _isDisposed = false;
  bool _hasConnectionError = false;
  String? _actionError;
  int _incidentEventVersion = 0;
  String? _activeIncidentId;
  String? _incidentStatus;
  IncidentTrackingUpdatedEvent? _trackingUpdate;
  final List<RescueSocketSubscription> _incidentSubscriptions = [];
  StreamSubscription<void>? _connectedSubscription;
  StreamSubscription<void>? _reconnectedSubscription;
  StreamSubscription<String?>? _disconnectedSubscription;
  StreamSubscription<Object>? _errorSubscription;

  bool get isLoading => _isLoading;
  bool get isRescueActive => _isRescueActive;
  bool get canClearRescue => _isRescueActive;
  String? get errorMessage =>
      _actionError ??
      (_hasConnectionError
          ? 'Live rescue updates are unavailable. Check your connection.'
          : null);
  String get incidentStatus => _incidentStatus ?? '';

  String get dispatchedMessage => switch (_incidentStatus) {
    'DETECTED' => 'Incident detected. Rescue coordination has started.',
    'DISPATCHING' => 'Responders are being dispatched.',
    'CLAIMED' => 'A responder has accepted the incident.',
    'EN_ROUTE' => 'A responder is on the way.',
    'ON_SCENE' => 'A responder has arrived at the scene.',
    'AWAITING_VERIFICATION' => 'Incident response is awaiting verification.',
    'ESCALATED' => 'The incident has been escalated for additional response.',
    'RESOLVED' => 'The incident has been resolved.',
    'CANCELLED' => 'The incident has been cancelled.',
    _ => 'Rescue response is being coordinated.',
  };
  String get activeUnit => _trackingUpdate == null
      ? ''
      : _trackingUpdate!.responderName ?? 'Responder';
  String get activeUnitDetails {
    final update = _trackingUpdate;
    if (update == null) return '';
    return 'ETA ${(update.etaSeconds / 60).ceil()} min';
  }

  String get activeUnitDistance {
    final update = _trackingUpdate;
    if (update == null) return '';
    return update.distanceMeters < 1000
        ? '${update.distanceMeters.round()} m'
        : '${(update.distanceMeters / 1000).toStringAsFixed(1)} km';
  }

  Future<void> initialize() async {
    if (_isInitialized || _isDisposed) return;
    _isInitialized = true;

    _connectedSubscription = _socketService.onConnected.listen(
      _handleSocketReady,
    );
    _reconnectedSubscription = _socketService.onReconnected.listen(
      _handleSocketReady,
    );
    _disconnectedSubscription = _socketService.onDisconnected.listen((reason) {
      developer.log(
        'Rescue socket disconnected: $reason',
        name: 'RescueController',
      );
      _hasConnectionError = true;
      _actionError = null;
      _notifyIfAlive();
    });
    _errorSubscription = _socketService.onError.listen((error) {
      developer.log(
        'Rescue socket connection failed',
        name: 'RescueController',
        error: error,
      );
      _hasConnectionError = true;
      _actionError = null;
      _notifyIfAlive();
    });

    try {
      final accessToken = await _tokenStorage.readAccessToken();
      if (_isDisposed) return;
      if (accessToken == null || accessToken.isEmpty) {
        throw StateError('No signed-in access token is available.');
      }

      await _hydrateOpenIncident();
      if (_isDisposed) return;
      _incidentSubscriptions
        ..add(_socketService.onIncidentCreated(_handleIncidentCreated))
        ..add(_socketService.onStatusChanged(_handleStatusChanged))
        ..add(_socketService.onTrackingUpdated(_handleTrackingUpdated));
      await _socketService.connect(accessToken: accessToken);
    } catch (error, stackTrace) {
      developer.log(
        'Could not initialize rescue socket updates',
        name: 'RescueController',
        error: error,
        stackTrace: stackTrace,
      );
      _hasConnectionError = true;
      _notifyIfAlive();
    }
  }

  void _handleSocketReady(_) {
    if (_isDisposed) return;
    _hasConnectionError = false;
    _actionError = null;
    _notifyIfAlive();
    unawaited(_hydrateOpenIncident());
  }

  Future<void> previewIncident() async {
    _isRescueActive = true;
    _activeIncidentId = null;
    _incidentStatus = null;
    _trackingUpdate = null;
    notifyListeners();
  }

  Future<void> requestRescue() async {
    _setLoading(true);
    try {
      _isRescueActive = true;
      _activeIncidentId = null;
      _incidentStatus = null;
      _trackingUpdate = null;
      notifyListeners();
      // TODO(backend): Create a rescue request and stream responder updates.
    } finally {
      _setLoading(false);
    }
  }

  Future<void> clearRescue() async {
    if (!canClearRescue || _isLoading) return;

    final incidentId = _activeIncidentId;
    if (incidentId == null) {
      _isRescueActive = false;
      _incidentStatus = null;
      notifyListeners();
      return;
    }

    _setLoading(true);
    _actionError = null;
    try {
      await _sosRepository.cancelIncident(incidentId);
      if (_activeIncidentId == incidentId) {
        _incidentStatus = 'CANCELLED';
        _activeIncidentId = null;
        _trackingUpdate = null;
        _isRescueActive = false;
      }
    } catch (error, stackTrace) {
      developer.log(
        'Could not cancel the active incident',
        name: 'RescueController',
        error: error,
        stackTrace: stackTrace,
      );
      _actionError = 'Could not stand down responders. Please try again.';
    } finally {
      _setLoading(false);
    }
  }

  void _handleIncidentCreated(IncidentCreatedEvent event) {
    _incidentEventVersion++;
    _activeIncidentId = event.incidentId;
    _incidentStatus = 'DETECTED';
    _trackingUpdate = null;
    _isRescueActive = true;
    _socketService.joinIncident(event.incidentId);
    notifyListeners();
  }

  void _handleStatusChanged(IncidentStatusChangedEvent event) {
    _incidentEventVersion++;
    if (event.incidentId != _activeIncidentId) return;

    _incidentStatus = event.status;
    if (event.status == 'RESOLVED' || event.status == 'CANCELLED') {
      _activeIncidentId = null;
      _trackingUpdate = null;
      _isRescueActive = false;
    }
    notifyListeners();
  }

  void _handleTrackingUpdated(IncidentTrackingUpdatedEvent event) {
    if (event.incidentId != _activeIncidentId) return;
    _trackingUpdate = event;
    notifyListeners();
  }

  Future<void> _hydrateOpenIncident() async {
    final eventVersion = _incidentEventVersion;
    try {
      final incidents = await _sosRepository.getOpenIncidents();
      if (_isDisposed || eventVersion != _incidentEventVersion) return;

      if (incidents.isEmpty) {
        if (_activeIncidentId != null) {
          _activeIncidentId = null;
          _incidentStatus = null;
          _trackingUpdate = null;
          _isRescueActive = false;
          notifyListeners();
        }
        return;
      }

      final incident = incidents.first;
      for (final openIncident in incidents) {
        _socketService.joinIncident(openIncident.id);
      }
      if (_activeIncidentId != incident.id) _trackingUpdate = null;
      _activeIncidentId = incident.id;
      _incidentStatus = incident.status;
      _isRescueActive = true;
      notifyListeners();
    } catch (error, stackTrace) {
      developer.log(
        'Could not hydrate the active incident',
        name: 'RescueController',
        error: error,
        stackTrace: stackTrace,
      );
      _actionError =
          'Could not load your active incident. Check your connection.';
      _notifyIfAlive();
    }
  }

  void _notifyIfAlive() {
    if (!_isDisposed) notifyListeners();
  }

  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    for (final subscription in _incidentSubscriptions) {
      subscription.cancel();
    }
    unawaited(_connectedSubscription?.cancel());
    unawaited(_reconnectedSubscription?.cancel());
    unawaited(_disconnectedSubscription?.cancel());
    unawaited(_errorSubscription?.cancel());
    if (_ownsSocketService) _socketService.dispose();
    super.dispose();
  }
}
