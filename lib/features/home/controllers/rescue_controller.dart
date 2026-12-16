import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:geolocator/geolocator.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

import '../../../core/constants/network_settings.dart';
import '../../../core/network/api_client.dart';
import '../../../core/storage/auth_token_storage.dart';
import '../../../data/datasources/comms_remote_data_source.dart';
import '../../../data/services/realtimekit_voice_service.dart';
import '../../../data/services/location_service.dart';
import '../../../data/services/rescue_sockets.dart';
import '../../../domain/entities/incident_sos.dart';
import '../../../domain/entities/open_incident.dart';
import '../../../domain/repositories/sos_repository.dart';

class RescueController extends ChangeNotifier {
  RescueController(
    this._sosRepository, {
    RescueSocketService? socketService,
    AuthTokenStorage? tokenStorage,
    LocationService? locationService,
    this._commsDataSource,
    RealtimeKitVoiceService? voiceService,
    FlutterTts? tts,
  }) : _socketService = socketService ?? RescueSocketService(),
       _ownsSocketService = socketService == null,
       _tokenStorage = tokenStorage ?? AuthTokenStorage(),
       _locationService = locationService ?? LocationService(),
       _voiceService = voiceService ?? RealtimeKitVoiceService(),
       _tts = tts ?? FlutterTts();

  final SosRepository _sosRepository;
  final RescueSocketService _socketService;
  final bool _ownsSocketService;
  final AuthTokenStorage _tokenStorage;
  final LocationService _locationService;
  final CommsRemoteDataSource? _commsDataSource;
  final RealtimeKitVoiceService _voiceService;
  final FlutterTts _tts;

  io.Socket? _commsSocket;
  String? _commsChannelId;
  int _commsSocketGeneration = 0;

  bool _isLoading = false;
  bool _isRescueActive = false;
  bool _isInitialized = false;
  bool _isDisposed = false;
  bool _hasConnectionError = false;
  String? _actionError;
  int _incidentEventVersion = 0;
  String? _activeIncidentId;
  String? _incidentStatus;
  List<OpenIncident> _openIncidents = const [];
  String? _voiceChannelId;
  String? _voiceError;
  bool _isVoiceJoining = false;
  Future<void>? _voiceDisconnectTask;
  bool _isMicMuted = true;
  bool _isMicActionInProgress = false;
  bool _isMicQueued = false;
  String? _micQueueId;
  String? _riderId;
  final List<String> _announcements = [];
  String? _lastSpokenStatus;
  IncidentTrackingUpdatedEvent? _trackingUpdate;
  final List<RescueSocketSubscription> _incidentSubscriptions = [];
  StreamSubscription<void>? _connectedSubscription;
  StreamSubscription<void>? _reconnectedSubscription;
  StreamSubscription<String?>? _disconnectedSubscription;
  StreamSubscription<Object>? _errorSubscription;

  bool get isLoading => _isLoading;
  bool get isRequestingRescue => _isLoading;
  bool get isRescueActive => _isRescueActive;
  bool get canClearRescue => _isRescueActive;
  bool get isPreviewMode => _isRescueActive && _activeIncidentId == null;
  String? get errorMessage =>
      _actionError ??
      (_hasConnectionError
          ? 'Live rescue updates are unavailable. Check your connection.'
          : null);
  String get incidentStatus => _incidentStatus ?? '';
  String? get voiceError => _voiceError;
  String get voiceStatus => _commsDataSource == null
      ? 'Responder voice is not configured. Spoken status remains available.'
      : 'Spoken updates use phone audio. Connect responder voice for two-way communication.';
  bool get isVoiceJoining => _isVoiceJoining;
  bool get isVoiceConnected => _voiceChannelId != null;
  bool get isCommsConnected => _commsSocket?.connected ?? false;
  bool get isMicMuted => _isMicMuted;
  bool get isMicActionInProgress => _isMicActionInProgress;
  bool get isMicQueued => _isMicQueued;
  bool get canRequestMicrophone => _micQueueId == null;
  List<String> get announcements => List.unmodifiable(_announcements);
  List<OpenIncident> get openIncidents => List.unmodifiable(_openIncidents);
  String? get activeIncidentId => _activeIncidentId;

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
      // connect() creates the underlying Socket.IO socket synchronously;
      // register incident event listeners only after that socket exists.
      await _socketService.connect(accessToken: accessToken);
      if (_isDisposed) return;
      _incidentSubscriptions
        ..add(_socketService.onIncidentCreated(_handleIncidentCreated))
        ..add(_socketService.onStatusChanged(_handleStatusChanged))
        ..add(_socketService.onTrackingUpdated(_handleTrackingUpdated));
      await _hydrateOpenIncident();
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

  Future<void> onAppResumed() async {
    if (_isDisposed) return;
    await ApiClient.refreshStoredSession();
    if (_isDisposed) return;

    try {
      final accessToken = await _tokenStorage.readAccessToken();
      if (_isDisposed) return;
      if (accessToken == null || accessToken.isEmpty) {
        _hasConnectionError = true;
        _notifyIfAlive();
        return;
      }

      final channelId = _commsChannelId;
      await _socketService.connect(accessToken: accessToken);
      if (_isDisposed || channelId == null) return;
      await _connectCommsSocket(channelId);
    } catch (error, stackTrace) {
      developer.log(
        'Could not reconnect rescue sockets after app resume',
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
    _incidentStatus = 'DETECTED';
    _trackingUpdate = null;
    notifyListeners();
  }

  Future<void> triggerManualSos() async {
    if (_isLoading || _isRescueActive || _isDisposed) return;

    _actionError = null;
    _setLoading(true);
    try {
      final Position? position = await _locationService.currentPosition();
      if (position == null) {
        _actionError = 'Could not get your location. Enable GPS and location permissions, then try again.';
        return;
      }

      final incidentId = await _sosRepository.createManualSos(
        latitude: position.latitude,
        longitude: position.longitude,
        threatType: ThreatType.other,
        threatCategory: ThreatCategory.assist,
        triggerSource: TriggerSource.manualSos,
      );

      if (_isDisposed) return;
      _activeIncidentId = incidentId;
      _incidentStatus = 'DETECTED';
      _openIncidents = [
        OpenIncident(id: incidentId, status: 'DETECTED'),
        ..._openIncidents.where((incident) => incident.id != incidentId),
      ];
      _trackingUpdate = null;
      _isRescueActive = true;
      _socketService.joinIncident(incidentId);
      unawaited(connectIncidentVoice());
      _announceStatus(_incidentStatus);
      notifyListeners();
    } catch (error, stackTrace) {
      developer.log(
        'Could not submit manual rescue request',
        name: 'RescueController',
        error: error,
        stackTrace: stackTrace,
      );
      _actionError = 'Could not send SOS. Check your connection and try again.';
    } finally {
      _setLoading(false);
    }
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
    // Invalidate any open-incident request that started before stand-down.
    // Otherwise its late response can restore the incident after cancellation.
    _incidentEventVersion++;
    if (incidentId == null) {
      _isRescueActive = false;
      _incidentStatus = null;
      _trackingUpdate = null;
      notifyListeners();
      return;
    }

    _setLoading(true);
    _actionError = null;
    try {
      await _sosRepository.cancelIncident(incidentId);
      // Also invalidate requests started while the cancellation was in flight.
      _incidentEventVersion++;
      if (_activeIncidentId == incidentId) {
        _openIncidents = _openIncidents
            .where((incident) => incident.id != incidentId)
            .toList(growable: false);
        _incidentStatus = 'CANCELLED';
        _activeIncidentId = null;
        _trackingUpdate = null;
        if (_openIncidents.isNotEmpty) {
          _selectIncidentState(_openIncidents.first);
        } else {
          _isRescueActive = false;
        }
        unawaited(_disconnectIncidentVoiceAndResume());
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
    _openIncidents = [
      OpenIncident(id: event.incidentId, status: 'DETECTED'),
      ..._openIncidents.where((incident) => incident.id != event.incidentId),
    ];
    _activeIncidentId = event.incidentId;
    _incidentStatus = 'DETECTED';
    _trackingUpdate = null;
    _isRescueActive = true;
    _socketService.joinIncident(event.incidentId);
    _announceStatus(_incidentStatus);
    unawaited(connectIncidentVoice());
    notifyListeners();
  }

  void _handleStatusChanged(IncidentStatusChangedEvent event) {
    _incidentEventVersion++;
    if (event.incidentId != _activeIncidentId) return;

    _incidentStatus = event.status;
    _openIncidents = _openIncidents
        .map(
          (incident) => incident.id == event.incidentId
              ? OpenIncident(id: incident.id, status: event.status)
              : incident,
        )
        .where((incident) => !_isTerminalIncidentStatus(incident.status))
        .toList(growable: false);
    _announceStatus(event.status);
    if (event.status == 'RESOLVED' || event.status == 'CANCELLED') {
      _activeIncidentId = null;
      _trackingUpdate = null;
      if (_openIncidents.isNotEmpty) {
        _selectIncidentState(_openIncidents.first);
      } else {
        _isRescueActive = false;
      }
      unawaited(_disconnectIncidentVoiceAndResume());
    }
    notifyListeners();
  }

  void _handleTrackingUpdated(IncidentTrackingUpdatedEvent event) {
    if (event.incidentId != _activeIncidentId) return;
    _trackingUpdate = event;
    _addAnnouncement(
      event.responderName == null
          ? 'Responder tracking updated. Estimated arrival in ${(event.etaSeconds / 60).ceil()} minutes.'
          : '${event.responderName} is ${(event.distanceMeters / 1000).toStringAsFixed(1)} kilometers away. Estimated arrival in ${(event.etaSeconds / 60).ceil()} minutes.',
    );
    notifyListeners();
  }

  Future<void> connectIncidentVoice() async {
    final incidentId = _activeIncidentId;
    final commsDataSource = _commsDataSource;
    if (incidentId == null ||
        commsDataSource == null ||
        _isVoiceJoining ||
        isVoiceConnected ||
        _isDisposed) {
      return;
    }

    _isVoiceJoining = true;
    _voiceError = null;
    _notifyIfAlive();
    try {
      final profile = await Future.wait([
        commsDataSource.getRiderDisplayName(),
        commsDataSource.getRiderId(),
      ]);
      final displayName = profile.first as String;
      _riderId = profile.last;
      final credentials = await commsDataSource.joinIncidentVoice(
        incidentId: incidentId,
        displayName: displayName,
      );
      await _voiceService.requestMicrophonePermission();
      await _voiceService.joinIncident(
        meetingId: credentials.meetingId,
        authToken: credentials.authToken,
      );
      if (_isDisposed || incidentId != _activeIncidentId) {
        await _voiceService.leave();
        return;
      }
      _voiceChannelId = credentials.channelId;
      _isMicMuted = true;
      _commsChannelId = credentials.channelId;
      unawaited(_connectCommsSocket(credentials.channelId));
      _addAnnouncement('Incident voice channel connected. Microphone muted.');
    } catch (error, stackTrace) {
      developer.log(
        'Could not join incident voice channel',
        name: 'RescueController',
        error: error,
        stackTrace: stackTrace,
      );
      _voiceError =
          'Responder voice unavailable. Status updates remain available.';
      _addAnnouncement(_voiceError!);
    } finally {
      _isVoiceJoining = false;
      _notifyIfAlive();
    }
  }

  Future<void> toggleIncidentMicrophone() async {
    final channelId = _voiceChannelId;
    final commsDataSource = _commsDataSource;
    if (channelId == null ||
        commsDataSource == null ||
        _isMicActionInProgress) {
      return;
    }
    _isMicActionInProgress = true;
    _voiceError = null;
    _notifyIfAlive();
    try {
      if (_isMicMuted) {
        final micRequest = await commsDataSource.requestIncidentMicrophone(
          channelId: channelId,
        );
        var granted = micRequest.isGranted;
        var queueId = micRequest.queueId;
        for (var attempt = 0; !granted && attempt < 5; attempt++) {
          await Future<void>.delayed(const Duration(seconds: 2));
          final queue = await commsDataSource.getIncidentRadioQueue(channelId);
          final ownEntry = queue
              .where((entry) => entry.userId == _riderId)
              .firstOrNull;
          if (ownEntry == null) continue;
          queueId = ownEntry.queueId;
          granted = ownEntry.status.toLowerCase() == 'speaking';
        }
        if (!granted) {
          _isMicQueued = true;
          _micQueueId = queueId;
          _addAnnouncement(
            'Microphone request is waiting for responder approval. Microphone stays muted.',
          );
          return;
        }
        _micQueueId = queueId;
        _isMicQueued = false;
        _isMicMuted = await _voiceService.setMuted(false);
        if (_isMicMuted) {
          throw StateError(
            'Microphone remained muted after permission was granted.',
          );
        }
        _addAnnouncement('Microphone enabled for incident voice.');
      } else {
        _isMicMuted = await _voiceService.setMuted(true);
        final queueId = _micQueueId;
        if (queueId != null) {
          await commsDataSource.releaseIncidentMicrophone(
            channelId: channelId,
            queueId: queueId,
          );
        }
        _isMicQueued = false;
        _micQueueId = null;
        _addAnnouncement('Microphone muted.');
      }
    } catch (error, stackTrace) {
      developer.log(
        'Could not change incident microphone state',
        name: 'RescueController',
        error: error,
        stackTrace: stackTrace,
      );
      _voiceError = 'Could not change microphone state. Check responder voice availability.';
    } finally {
      _isMicActionInProgress = false;
      _notifyIfAlive();
    }
  }

  Future<void> disconnectIncidentVoice() {
    unawaited(_disconnectCommsSocket());
    if (!isVoiceConnected) return Future<void>.value();
    final running = _voiceDisconnectTask;
    if (running != null) return running;

    final task = _performDisconnectIncidentVoice();
    _voiceDisconnectTask = task;
    return task.whenComplete(() {
      if (identical(_voiceDisconnectTask, task)) {
        _voiceDisconnectTask = null;
      }
    });
  }

  Future<void> _performDisconnectIncidentVoice() async {
    final channelId = _voiceChannelId;
    final commsDataSource = _commsDataSource;
    _voiceError = null;
    if (channelId != null && _micQueueId != null && commsDataSource != null) {
      try {
        await commsDataSource.releaseIncidentMicrophone(
          channelId: channelId,
          queueId: _micQueueId!,
        );
      } catch (error, stackTrace) {
        developer.log(
          'Could not release the incident microphone before leaving voice',
          name: 'RescueController',
          error: error,
          stackTrace: stackTrace,
        );
        _voiceError = 'Could not release the radio request before leaving.';
      }
    }
    try {
      await _voiceService.leave();
    } catch (error, stackTrace) {
      developer.log(
        'Could not leave incident voice channel',
        name: 'RescueController',
        error: error,
        stackTrace: stackTrace,
      );
      _voiceError ??= 'Could not leave incident voice.';
    } finally {
      _voiceChannelId = null;
      _isMicMuted = true;
      _isMicQueued = false;
      _micQueueId = null;
      _notifyIfAlive();
    }
  }

  Future<void> _disconnectIncidentVoiceAndResume() async {
    await disconnectIncidentVoice();
    if (!_isDisposed && _activeIncidentId != null) {
      await connectIncidentVoice();
    }
  }

  void _announceStatus(String? status) {
    if (status == null || status == _lastSpokenStatus) return;
    final message = _messageForStatus(status);
    if (message == null) return;
    _lastSpokenStatus = status;
    _addAnnouncement(message);
    unawaited(_speak(message));
  }

  String? _messageForStatus(String status) => switch (status) {
    'DETECTED' => 'Emergency request received. Stay in a safe location.',
    'DISPATCHING' => 'Responders are being dispatched.',
    'CLAIMED' => 'A responder has accepted your incident.',
    'EN_ROUTE' => 'A responder is on the way.',
    'ON_SCENE' => 'A responder has arrived at your location.',
    'AWAITING_VERIFICATION' =>
      'Your incident response is awaiting verification.',
    'ESCALATED' => 'Your incident has been escalated for additional response.',
    'RESOLVED' => 'Your incident has been resolved.',
    'CANCELLED' => 'Your incident has been cancelled.',
    _ => null,
  };

  Future<void> _speak(String message) async {
    try {
      await _tts.setLanguage('en-US');
      await _tts.setSpeechRate(0.48);
      await _tts.speak(message);
    } catch (error, stackTrace) {
      developer.log(
        'Could not speak rescue update',
        name: 'RescueController',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  void _addAnnouncement(String message) {
    if (_announcements.isNotEmpty && _announcements.first == message) return;
    _announcements.insert(0, message);
    if (_announcements.length > 8) _announcements.removeLast();
  }

  Future<void> _hydrateOpenIncident() async {
    final eventVersion = _incidentEventVersion;
    try {
      final incidents = await _sosRepository.getOpenIncidents();
      if (_isDisposed || eventVersion != _incidentEventVersion) return;

      final openIncidents = incidents
          .where((incident) => !_isTerminalIncidentStatus(incident.status))
          .toList(growable: false);
      _openIncidents = openIncidents;

      if (openIncidents.isEmpty) {
        _openIncidents = const [];
        if (_activeIncidentId != null || _isRescueActive) {
          _activeIncidentId = null;
          _incidentStatus = null;
          _trackingUpdate = null;
          _isRescueActive = false;
          unawaited(disconnectIncidentVoice());
          notifyListeners();
        }
        return;
      }

      for (final openIncident in openIncidents) {
        _socketService.joinIncident(openIncident.id);
      }
      final incident = openIncidents.firstWhere(
        (candidate) => candidate.id == _activeIncidentId,
        orElse: () => openIncidents.first,
      );
      if (_activeIncidentId != incident.id) _trackingUpdate = null;
      _activeIncidentId = incident.id;
      _incidentStatus = incident.status;
      _isRescueActive = true;
      _announceStatus(incident.status);
      unawaited(connectIncidentVoice());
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

  bool _isTerminalIncidentStatus(String status) {
    final normalized = status.trim().toUpperCase();
    return normalized == 'CANCELLED' || normalized == 'RESOLVED';
  }

  void selectIncident(String incidentId) {
    final incident = _openIncidents.where((item) => item.id == incidentId);
    if (incident.isEmpty || incidentId == _activeIncidentId) return;
    unawaited(disconnectIncidentVoice());
    _selectIncidentState(incident.first);
    unawaited(connectIncidentVoice());
    notifyListeners();
  }

  void _selectIncidentState(OpenIncident incident) {
    _activeIncidentId = incident.id;
    _incidentStatus = incident.status;
    _trackingUpdate = null;
    _isRescueActive = true;
    _lastSpokenStatus = null;
    _announceStatus(incident.status);
  }

  void _notifyIfAlive() {
    if (!_isDisposed) notifyListeners();
  }

  Future<void> _connectCommsSocket(String channelId) async {
    if (_isDisposed) return;
    if (_commsChannelId == channelId && _commsSocket?.connected == true) {
      return;
    }

    final token = await _tokenStorage.readAccessToken();
    if (_isDisposed || token == null || token.isEmpty) {
      return;
    }

    await _disconnectCommsSocket();
    if (_isDisposed) return;

    final generation = ++_commsSocketGeneration;
    final socket = io.io(
      NetworkSettings.commsSocketUrl,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .enableForceNew()
          .disableAutoConnect()
          .setAuth({'token': token})
          .setQuery({'channelId': channelId})
          .build(),
    );
    _commsSocket = socket;
    _commsChannelId = channelId;

    socket.on('connect', (_) {
      if (_isDisposed || generation != _commsSocketGeneration) return;
      _voiceError = null;
      _addAnnouncement('Connected to incident radio channel.');
      _notifyIfAlive();
    });
    socket.on('connect_error', (error) {
      if (_isDisposed || generation != _commsSocketGeneration) return;
      developer.log(
        'Comms socket connect error: $error',
        name: 'RescueController',
      );
      _voiceError = 'Could not connect to responder radio.';
      _notifyIfAlive();
    });
    socket.on('disconnect', (reason) {
      if (_isDisposed || generation != _commsSocketGeneration) return;
      _notifyIfAlive();
    });
    socket.on('comms.queue_updated', (data) {
      if (_isDisposed || generation != _commsSocketGeneration) return;
      _handleRadioQueueUpdate(data);
    });
    socket.on('comms.channel_closed', (data) {
      if (_isDisposed || generation != _commsSocketGeneration) return;
      _handleChannelClosed(data);
    });
    socket.connect();
  }

  void _handleRadioQueueUpdate(dynamic data) {
    if (data is! List) return;
    final riderId = _riderId;
    if (riderId == null) return;

    for (final entry in data) {
      if (entry is! Map<String, dynamic>) continue;
      final userId = entry['userId'];
      final status = entry['status'];
      final queueId = entry['queueId'];

      if (userId == riderId) {
        if (status == 'speaking' && _micQueueId == null) {
          _micQueueId = queueId?.toString();
          _isMicQueued = false;
        } else if (status == 'queued' && _micQueueId == null) {
          _micQueueId = queueId?.toString();
          _isMicQueued = true;
          _addAnnouncement('Microphone request is in queue.');
        }
        notifyListeners();
        return;
      }
    }
    // If rider not in queue, clear queue state
    if (_micQueueId != null && _isMicQueued) {
      _micQueueId = null;
      _isMicQueued = false;
      _addAnnouncement('Microphone request was cleared from the queue.');
      notifyListeners();
    }
  }

  void _handleChannelClosed(dynamic data) {
    final payload = data is Map<String, dynamic> ? data : null;
    final channelId = payload?['channelId'] ?? payload?['channel_id'];
    if (channelId is String && channelId != _commsChannelId) return;
    final reason = payload?['reason'];
    _addAnnouncement(
      reason == 'incident_resolved'
          ? 'Incident resolved. Voice channel closed.'
          : reason == 'incident_cancelled'
          ? 'Incident cancelled. Voice channel closed.'
          : 'Voice channel closed.',
    );
    final incidentId = _activeIncidentId;
    if (incidentId != null) {
      _incidentStatus = reason == 'incident_resolved'
          ? 'RESOLVED'
          : 'CANCELLED';
      _openIncidents = _openIncidents
          .where((incident) => incident.id != incidentId)
          .toList(growable: false);
      _activeIncidentId = null;
      _trackingUpdate = null;
      if (_openIncidents.isNotEmpty) {
        _selectIncidentState(_openIncidents.first);
      } else {
        _isRescueActive = false;
      }
    }
    unawaited(_disconnectIncidentVoiceAndResume());
    _notifyIfAlive();
  }

  Future<void> _disconnectCommsSocket() async {
    final socket = _commsSocket;
    _commsSocket = null;
    _commsChannelId = null;
    _commsSocketGeneration++;
    socket?.dispose();
  }

  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }

  /// Sets preview mode for testing rescue UI without real incident
  void setPreviewMode(bool enabled) {
    if (enabled) {
      _isRescueActive = true;
      _activeIncidentId = null;
      _incidentStatus = 'DETECTED';
      _trackingUpdate = null;
    } else {
      unawaited(clearRescue());
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    unawaited(_disconnectCommsSocket());
    for (final subscription in _incidentSubscriptions) {
      subscription.cancel();
    }
    unawaited(_connectedSubscription?.cancel());
    unawaited(_reconnectedSubscription?.cancel());
    unawaited(_disconnectedSubscription?.cancel());
    unawaited(_errorSubscription?.cancel());
    if (_ownsSocketService) _socketService.dispose();
    if (isVoiceConnected) unawaited(_voiceService.leave());
    unawaited(_tts.stop());
    super.dispose();
  }
}
