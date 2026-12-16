import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:socket_io_client/socket_io_client.dart' as io;

import '../../../core/constants/network_settings.dart';
import '../../../core/network/api_client.dart';
import '../../../core/storage/auth_token_storage.dart';
import '../../../data/datasources/comms_remote_data_source.dart';
import '../../../data/datasources/profile_remote_data_source.dart';
import '../../../data/services/realtimekit_voice_service.dart';
import '../../../domain/entities/comms_data.dart';
import '../../../domain/entities/open_incident.dart';
import '../../../domain/repositories/sos_repository.dart';

enum CommsMode { nearbyMap, radioChat, socialChat }

enum CommsConnectionState { disconnected, connecting, connected, reconnecting }

enum VoiceCallKind { incident, social }

class IncidentCommsRoom {
  const IncidentCommsRoom({
    required this.incidentId,
    required this.title,
    required this.details,
    required this.isOwner,
    this.peerResponseStatus,
  });

  final String incidentId;
  final String title;
  final String details;
  final bool isOwner;
  final String? peerResponseStatus;
}

/// Radius of the "nearby" ring in metres. Keep in sync with the map panel
/// (the 3 km circle) and with the radius the backend uses.
const double kNearbyRadiusMeters = 3000;

/// Prints every raw socket event in debug builds so you can compare the real
/// payloads with what [NearbyRider.fromJson] expects. Turn off when done.
const bool kLogCommsEvents = true;

/// Non-urgent riders that haven't been heard from for this long are dropped.
/// Critical / needs-help entries are never dropped automatically.
const Duration _kStaleAfter = Duration(minutes: 10);

class NearbyRider {
  const NearbyRider({
    required this.id,
    required this.status,
    required this.distance,
    required this.location,
    required this.updatedAt,
    required this.isCritical,
    required this.isNeedHelp,
    this.latitude,
    this.longitude,
    this.distanceMeters,
    this.updatedAtTime,
    this.riderName,
    this.platform,
    this.respondersInfo,
    this.riderInfo,
    this.respondersSummary,
    this.helpNeededText,
    this.crashDetectionText,
  });

  final String id;

  /// Display label: 'Critical', 'Needs help' or '' (no badge).
  final String status;

  /// Display text such as "900 m". Recomputed by the controller from real
  /// coordinates whenever possible.
  final String distance;
  final String location;

  /// Display text such as "2 min ago". Refreshed by the controller.
  final String updatedAt;
  final bool isCritical;
  final bool isNeedHelp;
  final double? latitude;
  final double? longitude;

  /// Raw distance in metres (used for filtering and sorting).
  final double? distanceMeters;

  /// Parsed timestamp of the last update, when the backend sends one.
  final DateTime? updatedAtTime;

  final String? riderName;
  final String? platform;
  final String? respondersInfo;
  final String? riderInfo;
  final String? respondersSummary;
  final String? helpNeededText;
  final String? crashDetectionText;

  NearbyRider copyWith({
    String? status,
    String? distance,
    String? location,
    String? updatedAt,
    bool? isCritical,
    bool? isNeedHelp,
    double? latitude,
    double? longitude,
    double? distanceMeters,
    DateTime? updatedAtTime,
    String? riderName,
    String? platform,
    String? respondersInfo,
    String? riderInfo,
    String? respondersSummary,
    String? helpNeededText,
    String? crashDetectionText,
  }) {
    return NearbyRider(
      id: id,
      status: status ?? this.status,
      distance: distance ?? this.distance,
      location: location ?? this.location,
      updatedAt: updatedAt ?? this.updatedAt,
      isCritical: isCritical ?? this.isCritical,
      isNeedHelp: isNeedHelp ?? this.isNeedHelp,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      distanceMeters: distanceMeters ?? this.distanceMeters,
      updatedAtTime: updatedAtTime ?? this.updatedAtTime,
      riderName: riderName ?? this.riderName,
      platform: platform ?? this.platform,
      respondersInfo: respondersInfo ?? this.respondersInfo,
      riderInfo: riderInfo ?? this.riderInfo,
      respondersSummary: respondersSummary ?? this.respondersSummary,
      helpNeededText: helpNeededText ?? this.helpNeededText,
      crashDetectionText: crashDetectionText ?? this.crashDetectionText,
    );
  }

  factory NearbyRider.fromJson(Map<String, dynamic> json) {
    final (latitude, longitude) = _coords(json);
    final distanceMeters = _number(json['distance_meters'] ?? json['distance']);
    final (critical, needHelp) = _flags(json);
    final rawTime =
        json['updated_at'] ??
        json['updatedAt'] ??
        json['time'] ??
        json['timestamp'] ??
        json['created_at'];

    final textDistance =
        json['distance'] is String && _number(json['distance']) == null
        ? _string(json['distance'])
        : _string(json['distance_label']);

    return NearbyRider(
      id: _string(json['id'] ?? json['rider_id'] ?? json['riderId']),
      status: critical
          ? 'Critical'
          : needHelp
          ? 'Needs help'
          : '',
      distance: distanceMeters == null
          ? textDistance
          : distanceLabel(distanceMeters),
      distanceMeters: distanceMeters,
      location: _locationText(json),
      updatedAt: _string(rawTime),
      updatedAtTime: _time(rawTime),
      isCritical: critical,
      isNeedHelp: needHelp,
      latitude: latitude,
      longitude: longitude,
      riderName:
          json['rider_name']?.toString() ??
          json['name']?.toString() ??
          _personName(json['driver']),
      platform:
          json['platform']?.toString() ??
          _mapValue(json['driver'], ['service_provider', 'platform']),
      respondersInfo:
          json['responders_info']?.toString() ??
          _responderText(json['responder']),
      riderInfo: json['rider_info']?.toString() ?? _driverInfo(json['driver']),
      respondersSummary:
          json['responders_summary']?.toString() ??
          _peersSummary(json['peers']),
      helpNeededText:
          json['help_needed_text']?.toString() ??
          json['helpNeededText']?.toString(),
      crashDetectionText:
          json['crash_detection_text']?.toString() ??
          json['crashDetectionText']?.toString(),
    );
  }

  /// Keys that carry status information. When none of them is present in an
  /// update, the rider's existing status must be kept.
  static const statusKeys = [
    'status',
    'alert_type',
    'is_critical',
    'needs_help',
    'need_help',
    'severity',
    'threat_level',
  ];

  static String rawStatus(Map<String, dynamic> json) =>
      _string(json['status'] ?? json['alert_type']);

  static String normalizeStatus(String s) =>
      s.toLowerCase().replaceAll(RegExp(r'[_\-]+'), ' ').trim();

  static (bool, bool) _flags(Map<String, dynamic> json) {
    final status = normalizeStatus(rawStatus(json));
    final severity = normalizeStatus(
      _string(json['severity'] ?? json['threat_level']),
    );
    final critical =
        json['is_critical'] == true ||
        status == 'critical' ||
        severity == 'critical';
    final needHelp =
        json['needs_help'] == true ||
        json['need_help'] == true ||
        status == 'needs help' ||
        status == 'need help' ||
        status == 'help needed';
    return (critical, needHelp);
  }

  /// Reads coordinates from flat keys or from a nested location object.
  static (double?, double?) _coords(Map<String, dynamic> json) {
    double? lat = _number(json['latitude'] ?? json['lat']);
    double? lng = _number(json['longitude'] ?? json['lng'] ?? json['lon']);
    if (!_validCoord(lat, lng)) {
      lat = null;
      lng = null;
      for (final key in const [
        'location',
        'position',
        'coords',
        'coordinates',
      ]) {
        final v = json[key];
        if (v is Map) {
          final la = _number(v['latitude'] ?? v['lat']);
          final ln = _number(v['longitude'] ?? v['lng'] ?? v['lon']);
          if (_validCoord(la, ln)) {
            lat = la;
            lng = ln;
            break;
          }
          // PostGIS GeoJSON points use [longitude, latitude].
          final coordinates = v['coordinates'];
          if (coordinates is List && coordinates.length >= 2) {
            final geoLng = _number(coordinates[0]);
            final geoLat = _number(coordinates[1]);
            if (_validCoord(geoLat, geoLng)) {
              lat = geoLat;
              lng = geoLng;
              break;
            }
          }
        }
      }
    }
    return (lat, lng);
  }

  static bool _validCoord(double? lat, double? lng) =>
      lat != null &&
      lng != null &&
      lat >= -90 &&
      lat <= 90 &&
      lng >= -180 &&
      lng <= 180 &&
      !(lat == 0 && lng == 0);

  static String _locationText(Map<String, dynamic> json) {
    final address = json['address'] ?? json['location_label'];
    if (address != null) return _string(address);
    final loc = json['location'];
    if (loc is String) return loc;
    if (loc is Map) {
      final label = loc['address'] ?? loc['label'] ?? loc['name'];
      if (label != null && label.toString().trim().isNotEmpty) {
        return label.toString();
      }
      final (latitude, longitude) = _coords(json);
      if (latitude != null && longitude != null) {
        return '${latitude.toStringAsFixed(5)}, ${longitude.toStringAsFixed(5)}';
      }
    }
    return '';
  }

  static bool isCoordinateLabel(String value) =>
      RegExp(r'^\s*-?\d+(?:\.\d+)?\s*,\s*-?\d+(?:\.\d+)?\s*$').hasMatch(value);

  static DateTime? _time(Object? value) {
    if (value is num) {
      final n = value.toInt();
      // Treat small numbers as seconds, large ones as milliseconds.
      return DateTime.fromMillisecondsSinceEpoch(
        n < 100000000000 ? n * 1000 : n,
      );
    }
    if (value is String) {
      final asNumber = num.tryParse(value);
      if (asNumber != null) return _time(asNumber);
      return DateTime.tryParse(value);
    }
    return null;
  }

  static String _string(Object? value) => value?.toString() ?? '';

  static Map<String, dynamic>? _objectMap(Object? value) => value is Map
      ? value.map((key, value) => MapEntry(key.toString(), value))
      : null;

  static String? _mapValue(Object? value, List<String> keys) {
    final map = _objectMap(value);
    for (final key in keys) {
      final item = map?[key];
      if (item != null && item.toString().trim().isNotEmpty) {
        return item.toString();
      }
    }
    return null;
  }

  static String? _personName(Object? value) {
    final map = _objectMap(value);
    if (map == null) return null;
    final name = [map['f_name'], map['l_name']]
        .where((part) => part != null && part.toString().trim().isNotEmpty)
        .join(' ');
    return name.isEmpty ? null : name;
  }

  static String? _driverInfo(Object? value) {
    final map = _objectMap(value);
    if (map == null) return null;
    final parts = <String>[];
    final plate = map['plate_number']?.toString();
    final bloodType = map['blood_type']?.toString();
    if (plate != null && plate.isNotEmpty) parts.add('Plate $plate');
    if (bloodType != null && bloodType.isNotEmpty) {
      parts.add('Blood type $bloodType');
    }
    return parts.isEmpty ? null : parts.join(' • ');
  }

  static String? _responderText(Object? value) {
    final map = _objectMap(value);
    if (map == null) return null;
    final agency = map['agency']?.toString();
    final unit = map['unit']?.toString();
    final label = [
      agency,
      unit,
    ].where((part) => part != null && part.isNotEmpty).join(' • ');
    if (label.isEmpty) return null;
    final distance = _number(map['current_distance_meters']);
    return distance == null ? label : '$label • ${distance.round()} m away';
  }

  static String? _peersSummary(Object? value) {
    if (value is! List || value.isEmpty) return null;
    final count = value.length;
    return '$count rider${count == 1 ? '' : 's'} responding';
  }

  static double? _number(Object? value) => value is num
      ? value.toDouble()
      : double.tryParse(value?.toString() ?? '');

  static String distanceLabel(double meters) => meters < 1000
      ? '${meters.round()} m'
      : '${(meters / 1000).toStringAsFixed(1)} km';
}

class CommsController extends ChangeNotifier {
  factory CommsController({
    required SosRepository locationRepository,
    required CommsRemoteDataSource commsRemoteDataSource,
    required ProfileRemoteDataSource profileRemoteDataSource,
    RealtimeKitVoiceService? voiceService,
    AuthTokenStorage? tokenStorage,
  }) {
    return CommsController._(
      locationRepository,
      commsRemoteDataSource,
      profileRemoteDataSource,
      voiceService ?? RealtimeKitVoiceService(),
      tokenStorage ?? AuthTokenStorage(),
    );
  }

  CommsController._(
    this._locationRepository,
    this._commsRemoteDataSource,
    this._profileRemoteDataSource,
    this._voiceService,
    this._tokenStorage,
  );

  final AuthTokenStorage _tokenStorage;
  final SosRepository _locationRepository;
  final CommsRemoteDataSource _commsRemoteDataSource;
  final ProfileRemoteDataSource _profileRemoteDataSource;
  final RealtimeKitVoiceService _voiceService;
  final Map<String, NearbyRider> _riders = {};
  final Map<String, int> _geocodeGeneration = {};
  final Map<String, DateTime> _lastSeen = {};
  List<NearbyRider> _visible = const [];

  io.Socket? _gpsSocket;
  io.Socket? _incidentsSocket;
  io.Socket? _channelSocket;
  io.Socket? _socialChatSocket;
  io.Socket? _voicePresenceSocket;
  String? _channelSocketChannelId;
  bool _gpsUp = false;
  bool _incidentsUp = false;

  Timer? _reconnectTimer;
  Timer? _ticker;
  StreamSubscription<Position>? _positionSub;
  Future<void> _locationUpdateQueue = Future<void>.value();
  int _channelGeneration = 0;
  bool _disposed = false;
  bool _initialized = false;
  int _reconnectAttempt = 0;

  CommsMode _mode = CommsMode.nearbyMap;
  Position? _position;
  bool _isLoadingLocation = false;
  String? _locationError;
  String? _connectionError;
  String? _commsError;
  ActiveCommsChannel? _activeChannel;
  SocialChatChannel? _socialChatChannel;
  List<SocialChatMessage> _socialChatMessages = const [];
  String? _socialChatError;
  bool _isJoiningSocialChat = false;
  bool _isSendingSocialChatMessage = false;
  List<CommsMessage> _messages = const [];
  List<RadioQueueEntry> _radioQueue = const [];
  bool _isSendingMessage = false;
  List<ParticipantProfile> _channelParticipants = const [];
  String? _participantNamesError;
  String? _participantsLoadingChannelId;
  String? _currentParticipantId;
  List<OpenIncident> _ownIncidents = const [];
  final Map<String, String> _peerResponseStatuses = {};
  bool _isLoadingIncidentRooms = false;
  bool _isSelectingIncidentRoom = false;
  String? _selectingIncidentId;
  String? _incidentRoomsError;
  String? _selectedIncidentId;
  bool _isIncidentRoomChatOpen = false;
  int _roomSelectionOperation = 0;
  VoiceCallState _voiceCallState = VoiceCallState.disconnected;
  VoiceCallKind? _voiceCallKind;
  bool _isVoiceActionInProgress = false;
  bool _isVoiceMuted = false;
  String? _voiceError;
  String? _voicePresenceError;
  String? _voiceGeohash;
  String? _voiceDisplayName;
  final Map<String, String> _voicePeers = {};
  int _voicePeerCount = 0;
  int _voiceOperation = 0;
  CommsConnectionState _connectionState = CommsConnectionState.disconnected;

  CommsMode get mode => _mode;
  Position? get position => _position;
  bool get isLoadingLocation => _isLoadingLocation;
  String? get locationError => _locationError;
  String? get connectionError => _connectionError;
  String? get commsError => _commsError;
  ActiveCommsChannel? get activeChannel => _activeChannel;
  List<IncidentCommsRoom> get incidentRooms => _buildIncidentRooms();
  bool get isLoadingIncidentRooms => _isLoadingIncidentRooms;
  bool get isSelectingIncidentRoom => _isSelectingIncidentRoom;
  String? get selectingIncidentId => _selectingIncidentId;
  String? get incidentRoomsError => _incidentRoomsError;
  bool get isIncidentRoomChatOpen => _isIncidentRoomChatOpen;
  bool get isActiveIncidentOwner =>
      _activeChannel != null &&
      _ownIncidents.any(
        (incident) => incident.id == _activeChannel!.incidentId,
      );
  bool get canMarkActiveIncidentEnRoute =>
      _activeChannel != null &&
      !isActiveIncidentOwner &&
      !const {'en_route', 'on_scene'}.contains(
        _peerResponseStatuses[_activeChannel!.incidentId]?.toLowerCase(),
      );
  SocialChatChannel? get socialChatChannel => _socialChatChannel;
  List<SocialChatMessage> get socialChatMessages => _socialChatMessages;
  String? get socialChatError => _socialChatError;
  bool get isJoiningSocialChat => _isJoiningSocialChat;
  bool get isSendingSocialChatMessage => _isSendingSocialChatMessage;
  List<CommsMessage> get messages => _messages;
  int get participantCount => _channelParticipants.length;
  String? get currentParticipantId => _currentParticipantId;
  String? get participantNamesError => _participantNamesError;
  String? participantNameFor(String? participantId) {
    if (participantId == null) return null;
    for (final participant in _channelParticipants) {
      if (participant.id == participantId && participant.name.isNotEmpty) {
        return participant.name;
      }
    }
    return null;
  }

  List<RadioQueueEntry> get radioQueue => _radioQueue;
  bool get isSendingMessage => _isSendingMessage;
  VoiceCallState get voiceCallState => _voiceCallState;
  bool get isVoiceActionInProgress => _isVoiceActionInProgress;
  bool get isVoiceMuted => _isVoiceMuted;
  String? get voiceError => _voiceError;
  String? get voicePresenceError => _voicePresenceError;
  String? get voiceGeohash => _voiceGeohash;
  int get voicePeerCount => _voicePeerCount;
  List<String> get voicePeerNames => List.unmodifiable(_voicePeers.values);
  bool get canJoinVoice => _position != null;
  bool get isCommsConnected => _channelSocket?.connected ?? false;
  CommsConnectionState get connectionState => _connectionState;
  bool get isConnected => _connectionState == CommsConnectionState.connected;

  /// Whether the incident-specific voice call is joined.
  bool get canJoinIncidentVoice =>
      _activeChannel != null &&
      (isActiveIncidentOwner ||
          const {'en_route', 'on_scene'}.contains(
            _peerResponseStatuses[_activeChannel!.incidentId]?.toLowerCase(),
          )) &&
      _voiceCallState == VoiceCallState.disconnected;
  bool get isIncidentVoiceJoined => _voiceCallState == VoiceCallState.joined;

  /// Riders and incidents inside [kNearbyRadiusMeters], most urgent first
  /// (critical, then needs help, then the rest), nearest first within a group.
  /// Distance and "x min ago" labels are computed here from real data.
  List<NearbyRider> get nearbyRiders => _visible;

  // Kept for compatibility; the map panel builds its own markers and circle.
  Set<Marker> get riderMarkers => {
    if (_position != null)
      Marker(
        markerId: const MarkerId('current-rider'),
        position: LatLng(_position!.latitude, _position!.longitude),
        infoWindow: const InfoWindow(title: 'You are here'),
        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
      ),
    for (final rider in _riders.values)
      if (rider.latitude != null && rider.longitude != null)
        Marker(
          markerId: MarkerId(rider.id),
          position: LatLng(rider.latitude!, rider.longitude!),
          infoWindow: InfoWindow(title: rider.id),
          icon: BitmapDescriptor.defaultMarkerWithHue(
            rider.isCritical
                ? BitmapDescriptor.hueRed
                : BitmapDescriptor.hueOrange,
          ),
        ),
  };

  Set<Circle> get coverageCircles => {
    if (_position != null)
      Circle(
        circleId: const CircleId('nearby-coverage'),
        center: LatLng(_position!.latitude, _position!.longitude),
        radius: kNearbyRadiusMeters,
        fillColor: const Color(0x1434C759),
        strokeColor: const Color(0x9934C759),
        strokeWidth: 2,
      ),
  };

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;
    // Refreshes "x min ago" labels and drops stale non-urgent riders.
    _ticker = Timer.periodic(const Duration(seconds: 30), (_) {
      _pruneStale();
      _notify();
    });
    await Future.wait([
      refreshLocation(),
      connect(),
      refreshCommsChannel(),
      refreshIncidentRooms(),
      refreshSocialChat(),
    ]);
  }

  Future<void> onAppResumed() async {
    if (_disposed) return;
    await ApiClient.refreshStoredSession();
    if (_disposed) return;

    final shouldRefreshSocialChat = _socialChatChannel != null;
    final reconnectVoicePresence =
        _voiceCallState != VoiceCallState.disconnected &&
        _voiceGeohash != null &&
        _voiceDisplayName != null;
    final voiceGeohash = _voiceGeohash;
    final voiceDisplayName = _voiceDisplayName;

    _reconnectTimer?.cancel();
    _teardownSockets();
    _disconnectChannelSocket();
    _disconnectSocialChatSocket();
    _disconnectVoicePresence();
    _connectionState = CommsConnectionState.disconnected;

    await refreshLocation();
    await refreshIncidentRooms();
    await connect();
    final selectedRoom = _selectedIncidentId == null
        ? null
        : _findIncidentRoom(_selectedIncidentId!);
    if (selectedRoom != null && _isIncidentRoomChatOpen) {
      await _joinIncidentRoom(selectedRoom);
    } else {
      await _refreshActiveChannel();
    }
    if (shouldRefreshSocialChat) await refreshSocialChat();
    if (reconnectVoicePresence &&
        voiceGeohash != null &&
        voiceDisplayName != null) {
      try {
        await _connectVoicePresence(
          geohash: voiceGeohash,
          displayName: voiceDisplayName,
          operation: _voiceOperation,
        );
      } catch (error) {
        if (_disposed) return;
        _voicePresenceError = 'Nearby voice presence unavailable: $error';
        _notify();
      }
    }
  }

  void selectMode(CommsMode mode) {
    if (_mode == mode) return;
    if (_mode == CommsMode.radioChat &&
        mode != CommsMode.radioChat &&
        _isIncidentRoomChatOpen) {
      unawaited(closeIncidentRoomChat());
    }
    _mode = mode;
    _notify();
  }

  Future<void> closeIncidentRoomChat() async {
    if (_disposed || !_isIncidentRoomChatOpen) return;
    _isIncidentRoomChatOpen = false;
    _messages = const [];
    _radioQueue = const [];
    _channelParticipants = const [];
    _participantNamesError = null;
    _disconnectChannelSocket();
    _notify();
    if (_voiceCallKind == VoiceCallKind.incident &&
        _voiceCallState != VoiceCallState.disconnected) {
      await leaveVoiceCall();
    }
  }

  // ---------------------------------------------------------------------
  // Sockets
  // ---------------------------------------------------------------------

  static const _incidentEvents = [
    'incident.created',
    'incident.status_changed',
    'incident.escalated',
    'incident.verified',
    'incident.threat_level_changed',
    'incident.peer_responded',
    'incident.severity_changed',
    'incident.peer_stand_down',
    'incident.peer_nearby',
    'incident.wave_offer',
    'incident.tracking_updated',
    'report.status_changed',
  ];

  Future<void> connect() async {
    if (_disposed ||
        _connectionState == CommsConnectionState.connecting ||
        _connectionState == CommsConnectionState.reconnecting ||
        _connectionState == CommsConnectionState.connected) {
      return;
    }

    _reconnectTimer?.cancel();
    _setConnectionState(
      _reconnectAttempt == 0
          ? CommsConnectionState.connecting
          : CommsConnectionState.reconnecting,
    );

    try {
      final token = await _tokenStorage.readAccessToken();
      if (_disposed) return;
      if (token == null || token.isEmpty) {
        throw const CommsConnectionException(
          'You must be signed in to receive nearby rider updates.',
        );
      }

      // Never leave an old pair of sockets (and their listeners) alive.
      _teardownSockets();

      final options = io.OptionBuilder()
          .setTransports(['websocket'])
          .enableForceNew() // one separate connection per namespace
          .disableAutoConnect()
          .setAuth({'token': token})
          .build();

      final gps = io.io(NetworkSettings.gpsSocketUrl, options);
      final incidents = io.io(NetworkSettings.incidentSocketUrl, options);
      _gpsSocket = gps;
      _incidentsSocket = incidents;

      gps.on('connect', (_) => _handleSocketConnected(gps));
      incidents.on('connect', (_) => _handleSocketConnected(incidents));

      // Pass the Socket.IO event name along: the payload itself usually does
      // not say which event it belongs to.
      gps.on('gps-update', (data) => _handleSocketMessage('gps-update', data));
      for (final event in _incidentEvents) {
        incidents.on(event, (data) => _handleSocketMessage(event, data));
      }

      gps.on('connect_error', (e) => _handleSocketClosed(gps, e));
      incidents.on('connect_error', (e) => _handleSocketClosed(incidents, e));
      gps.on('disconnect', (e) => _handleSocketClosed(gps, e));
      incidents.on('disconnect', (e) => _handleSocketClosed(incidents, e));

      gps.connect();
      incidents.connect();
    } on CommsConnectionException catch (error) {
      _handleConnectionFailure(error.message);
    } on FormatException catch (error) {
      _handleConnectionFailure(error.message);
    } catch (error) {
      _handleConnectionFailure(error.toString());
    }
  }

  Future<void> disconnect() async {
    _reconnectTimer?.cancel();
    _reconnectAttempt = 0;
    _teardownSockets();
    _disconnectChannelSocket();
    if (!_disposed) _setConnectionState(CommsConnectionState.disconnected);
  }

  Future<void> refreshCommsChannel() => _refreshActiveChannel();

  Future<void> refreshIncidentRooms() async {
    if (_disposed) return;
    _isLoadingIncidentRooms = true;
    _incidentRoomsError = null;
    _notify();
    try {
      final incidents = await _locationRepository.getOpenIncidents();
      if (_disposed) return;
      _ownIncidents = incidents
          .where(
            (incident) => !_terminalStatuses.contains(
              NearbyRider.normalizeStatus(
                NearbyRider.rawStatus({'status': incident.status}),
              ),
            ),
          )
          .toList(growable: false);
    } catch (error) {
      if (_disposed) return;
      _incidentRoomsError = 'Could not load your active incidents: $error';
    } finally {
      if (!_disposed) {
        _isLoadingIncidentRooms = false;
        _notify();
      }
    }
  }

  List<IncidentCommsRoom> _buildIncidentRooms() {
    final rooms = <IncidentCommsRoom>[];
    final incidentIds = <String>{};
    for (final incident in _ownIncidents) {
      incidentIds.add(incident.id);
      rooms.add(
        IncidentCommsRoom(
          incidentId: incident.id,
          title: 'My incident',
          details: incident.status.replaceAll('_', ' '),
          isOwner: true,
        ),
      );
    }
    for (final rider in _visible) {
      if (!incidentIds.add(rider.id)) continue;
      rooms.add(
        IncidentCommsRoom(
          incidentId: rider.id,
          title: rider.riderName?.trim().isNotEmpty == true
              ? rider.riderName!.trim()
              : 'Peer rider incident',
          details: [
            if (rider.status.isNotEmpty) rider.status,
            if (rider.location.isNotEmpty) rider.location,
          ].join(' · '),
          isOwner: false,
          peerResponseStatus: _peerResponseStatuses[rider.id],
        ),
      );
    }
    final activeChannel = _activeChannel;
    if (activeChannel != null && incidentIds.add(activeChannel.incidentId)) {
      rooms.add(
        IncidentCommsRoom(
          incidentId: activeChannel.incidentId,
          title: activeChannel.channelName,
          details: activeChannel.incidentStatus.replaceAll('_', ' '),
          isOwner: false,
          peerResponseStatus: _peerResponseStatuses[activeChannel.incidentId],
        ),
      );
    }
    return List.unmodifiable(rooms);
  }

  IncidentCommsRoom? _findIncidentRoom(String incidentId) {
    for (final room in incidentRooms) {
      if (room.incidentId == incidentId) return room;
    }
    return null;
  }

  Future<void> selectCommsRoom(IncidentCommsRoom room) async {
    if (_disposed) return;
    final operation = ++_roomSelectionOperation;
    _isSelectingIncidentRoom = true;
    _selectingIncidentId = room.incidentId;
    _commsError = null;
    _notify();
    try {
      if (!room.isOwner) {
        final status = _peerResponseStatuses[room.incidentId]?.toLowerCase();
        if (!const {'acknowledged', 'en_route', 'on_scene'}.contains(status)) {
          await _commsRemoteDataSource.recordPeerResponse(
            incidentId: room.incidentId,
            status: 'acknowledged',
          );
          if (_disposed || operation != _roomSelectionOperation) return;
          _peerResponseStatuses[room.incidentId] = 'acknowledged';
        }
      }
      if (operation == _roomSelectionOperation) {
        await _joinIncidentRoom(room, selectionOperation: operation);
      }
    } catch (error) {
      if (!_disposed && operation == _roomSelectionOperation) {
        _commsError = 'Could not respond to incident: $error';
      }
    } finally {
      if (!_disposed && operation == _roomSelectionOperation) {
        _isSelectingIncidentRoom = false;
        _selectingIncidentId = null;
        _notify();
      }
    }
  }

  Future<void> refreshSocialChat() async {
    try {
      final channel = await _commsRemoteDataSource.getSocialChatLounge();
      if (_disposed) return;
      final changed = _socialChatChannel?.id != channel.id;
      _socialChatChannel = channel;
      if (!channel.isJoined) {
        _socialChatMessages = const [];
        _disconnectSocialChatSocket();
        _socialChatError = null;
        _notify();
        return;
      }
      if (changed) {
        _socialChatMessages = const [];
        _disconnectSocialChatSocket();
      }
      await _loadSocialChatMessages(channel.id);
      if (!_disposed) _connectSocialChatSocket(channel.id);
      _socialChatError = null;
    } catch (error) {
      if (!_disposed) _socialChatError = 'Could not load social chat: $error';
    }
    _notify();
  }

  Future<void> joinSocialChatLounge() async {
    final channel = _socialChatChannel;
    if (_disposed ||
        _isJoiningSocialChat ||
        channel == null ||
        channel.isJoined) {
      return;
    }

    _isJoiningSocialChat = true;
    _socialChatError = null;
    _notify();
    try {
      await _commsRemoteDataSource.joinSocialChatLounge(channel.id);
      if (_disposed) return;
      await refreshSocialChat();
    } catch (error) {
      if (!_disposed) _socialChatError = 'Could not join social chat: $error';
    } finally {
      _isJoiningSocialChat = false;
      _notify();
    }
  }

  Future<void> _loadSocialChatMessages(String channelId) async {
    final messages = await _commsRemoteDataSource.getSocialChatMessages(
      channelId,
    );
    if (_disposed || _socialChatChannel?.id != channelId) return;
    _socialChatMessages = [...messages]
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  }

  Future<void> _connectSocialChatSocket(String channelId) async {
    if (_socialChatSocket?.connected == true) return;
    final token = await _tokenStorage.readAccessToken();
    if (_disposed ||
        _socialChatChannel?.id != channelId ||
        token == null ||
        token.isEmpty) {
      return;
    }
    _disconnectSocialChatSocket();
    final socket = io.io(
      NetworkSettings.socialCommsSocketUrl,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .enableForceNew()
          .disableAutoConnect()
          .setAuth({'token': token})
          .setQuery({'channelId': channelId})
          .build(),
    );
    _socialChatSocket = socket;
    socket.on('social.message_new', (raw) {
      try {
        if (raw is! Map) {
          throw const FormatException('Invalid social chat event.');
        }
        final message = SocialChatMessage.fromJson(
          Map<String, dynamic>.from(raw),
        );
        if (message.channelId != _socialChatChannel?.id ||
            _socialChatMessages.any((item) => item.id == message.id)) {
          return;
        }
        _socialChatMessages = [..._socialChatMessages, message]
          ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
        _socialChatError = null;
        _notify();
      } catch (error) {
        _socialChatError = 'Could not read social chat update: $error';
        _notify();
      }
    });
    socket.on('connect_error', (error) {
      if (identical(socket, _socialChatSocket)) {
        _socialChatError = 'Could not connect to social chat: $error';
        _notify();
      }
    });
    socket.connect();
  }

  void _disconnectSocialChatSocket() {
    final socket = _socialChatSocket;
    _socialChatSocket = null;
    socket?.dispose();
  }

  Future<void> sendSocialChatMessage({
    required String channelId,
    required String text,
  }) async {
    final content = text.trim();
    if (_disposed || content.isEmpty || _isSendingSocialChatMessage) {
      return;
    }
    _isSendingSocialChatMessage = true;
    _socialChatError = null;
    _notify();
    try {
      final message = await _commsRemoteDataSource.sendSocialChatMessage(
        channelId,
        content,
      );
      if (_disposed) return;
      _currentParticipantId = message.senderId;
      if (!_socialChatMessages.any((item) => item.id == message.id)) {
        _socialChatMessages = [..._socialChatMessages, message]
          ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
      }
    } catch (error) {
      if (!_disposed) _socialChatError = 'Could not send message: $error';
    } finally {
      _isSendingSocialChatMessage = false;
      _notify();
    }
  }

  Future<void> selectRescueChannel(String incidentId) async {
    if (_disposed || incidentId.isEmpty) return;
    final room = _findIncidentRoom(incidentId);
    if (room == null) {
      _commsError = 'This incident is not available in the room list.';
      _notify();
      return;
    }
    await selectCommsRoom(room);
  }

  /// Record the response state, then join the incident chat room.
  Future<bool> respondToIncident({
    required String incidentId,
    required String status,
  }) async {
    if (_disposed || incidentId.isEmpty) return false;
    final operation = ++_roomSelectionOperation;
    _isSelectingIncidentRoom = true;
    _selectingIncidentId = incidentId;
    _commsError = null;
    _notify();
    try {
      await _commsRemoteDataSource.recordPeerResponse(
        incidentId: incidentId,
        status: status,
      );
      if (_disposed || operation != _roomSelectionOperation) return false;
      _peerResponseStatuses[incidentId] = status.toLowerCase();
      final room = _findIncidentRoom(incidentId);
      if (room == null) {
        _commsError = 'This incident is not available in the room list.';
        _notify();
        return false;
      }
      await _joinIncidentRoom(room, selectionOperation: operation);
      return true;
    } catch (error) {
      if (!_disposed && operation == _roomSelectionOperation) {
        _commsError = 'Could not respond to incident: $error';
        _notify();
      }
      return false;
    } finally {
      if (!_disposed && operation == _roomSelectionOperation) {
        _isSelectingIncidentRoom = false;
        _selectingIncidentId = null;
        _notify();
      }
    }
  }

  Future<void> _joinIncidentRoom(
    IncidentCommsRoom room, {
    int? selectionOperation,
  }) async {
    final generation = ++_channelGeneration;
    _isSelectingIncidentRoom = true;
    _selectingIncidentId = room.incidentId;
    _commsError = null;
    _notify();
    try {
      if (_activeChannel?.incidentId != room.incidentId &&
          _voiceCallState != VoiceCallState.disconnected) {
        await leaveVoiceCall();
      }
      if (_disposed ||
          generation != _channelGeneration ||
          (selectionOperation != null &&
              selectionOperation != _roomSelectionOperation)) {
        return;
      }

      final displayName = await _commsRemoteDataSource.getRiderDisplayName();
      if (_disposed ||
          generation != _channelGeneration ||
          (selectionOperation != null &&
              selectionOperation != _roomSelectionOperation)) {
        return;
      }
      final credentials = await _commsRemoteDataSource.joinIncidentVoice(
        incidentId: room.incidentId,
        displayName: displayName,
      );
      if (_disposed ||
          generation != _channelGeneration ||
          (selectionOperation != null &&
              selectionOperation != _roomSelectionOperation)) {
        return;
      }

      final channelChanged = _activeChannel?.channelId != credentials.channelId;
      _selectedIncidentId = room.incidentId;
      _activeChannel = ActiveCommsChannel(
        channelId: credentials.channelId,
        incidentId: room.incidentId,
        channelName: room.title,
        incidentStatus: room.details,
      );
      _isIncidentRoomChatOpen = true;
      if (channelChanged) {
        _messages = const [];
        _radioQueue = const [];
        _channelParticipants = const [];
        _participantNamesError = null;
        _disconnectChannelSocket();
      }
      final profile = credentials.profile;
      if (profile != null) {
        _currentParticipantId = profile.id;
        _channelParticipants = [
          ..._channelParticipants.where(
            (participant) => participant.id != profile.id,
          ),
          profile,
        ];
      }
      _notify();
      await _loadCommsSnapshot(credentials.channelId, generation);
      if (_disposed || generation != _channelGeneration) return;
      await _connectChannelSocket(credentials.channelId, generation);
    } catch (error) {
      if (_disposed ||
          generation != _channelGeneration ||
          (selectionOperation != null &&
              selectionOperation != _roomSelectionOperation)) {
        return;
      }
      _commsError = 'Could not join incident chat: $error';
      _notify();
    } finally {
      if (!_disposed &&
          generation == _channelGeneration &&
          (selectionOperation == null ||
              selectionOperation == _roomSelectionOperation)) {
        _isSelectingIncidentRoom = false;
        _selectingIncidentId = null;
        _notify();
      }
    }
  }

  /// Join the incident-specific voice call using RealtimeKit credentials.
  Future<void> joinIncidentVoice() async {
    final channel = _activeChannel;
    if (_disposed ||
        channel == null ||
        !canJoinIncidentVoice ||
        _voiceCallState != VoiceCallState.disconnected) {
      return;
    }

    final operation = ++_voiceOperation;
    _voiceCallKind = VoiceCallKind.incident;
    _voiceCallState = VoiceCallState.joining;
    _voiceError = null;
    _notify();

    try {
      await _voiceService.requestMicrophonePermission();
      if (_disposed || operation != _voiceOperation) return;
      final profile = await _profileRemoteDataSource.getRiderProfile();
      if (_disposed || operation != _voiceOperation) return;
      final displayName =
          [profile.firstName, profile.middleName, profile.lastName]
              .whereType<String>()
              .map((name) => name.trim())
              .where((name) => name.isNotEmpty)
              .join(' ');
      if (displayName.isEmpty) {
        throw StateError(
          'Add your name to your rider profile before joining voice.',
        );
      }

      final credentials = await _commsRemoteDataSource.joinIncidentVoice(
        incidentId: channel.incidentId,
        displayName: displayName,
      );
      if (_disposed || operation != _voiceOperation) return;

      await _voiceService.joinIncident(
        meetingId: credentials.meetingId,
        authToken: credentials.authToken,
      );
      if (_disposed) return;
      if (operation != _voiceOperation) {
        try {
          await _voiceService.leave();
        } catch (error, stackTrace) {
          developer.log(
            'Could not leave incident voice after cancelling a join',
            name: 'CommsController',
            error: error,
            stackTrace: stackTrace,
          );
        }
        return;
      }

      _voiceCallState = VoiceCallState.joined;
      _isVoiceMuted = false;
      _voiceError = null;
    } catch (error) {
      if (_disposed || operation != _voiceOperation) return;
      _voiceCallState = VoiceCallState.disconnected;
      _voiceCallKind = null;
      _voiceError = 'Could not join incident voice: $error';
    } finally {
      if (!_disposed && operation == _voiceOperation) _notify();
    }
  }

  Future<void> _refreshActiveChannel({bool waitForCreation = false}) async {
    final generation = ++_channelGeneration;
    try {
      ActiveCommsChannel? channel;
      final attempts = waitForCreation ? 10 : 1;
      for (var attempt = 0; attempt < attempts; attempt++) {
        channel = await _commsRemoteDataSource.getActiveChannel();
        if (_disposed || generation != _channelGeneration) return;
        if (channel != null || attempt + 1 == attempts) break;
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }

      final changed = _activeChannel?.channelId != channel?.channelId;

      if (_selectedIncidentId != null &&
          channel != null &&
          channel.incidentId != _selectedIncidentId) {
        return;
      }

      if (channel == null) {
        _activeChannel = null;
        _selectedIncidentId = null;
        _isIncidentRoomChatOpen = false;
        _messages = const [];
        _radioQueue = const [];
        _channelParticipants = const [];
        _participantNamesError = null;
        _commsError = null;
        _disconnectChannelSocket();
        if (_voiceCallKind == VoiceCallKind.incident &&
            _voiceCallState != VoiceCallState.disconnected) {
          unawaited(leaveVoiceCall());
        }
        _notify();
        return;
      }

      _activeChannel = channel;
      _selectedIncidentId ??= channel.incidentId;
      _commsError = null;
      if (changed) {
        _messages = const [];
        _radioQueue = const [];
        _channelParticipants = const [];
        _participantNamesError = null;
        _disconnectChannelSocket();
      }
      _notify();

      if (!_isIncidentRoomChatOpen) return;
      await _loadCommsSnapshot(channel.channelId, generation);
      if (_disposed || generation != _channelGeneration) return;
      await _connectChannelSocket(channel.channelId, generation);
    } catch (error) {
      if (_disposed || generation != _channelGeneration) return;
      _commsError = 'Could not load the active comms channel: $error';
      _notify();
    }
  }

  Future<void> _loadCommsSnapshot(String channelId, int generation) async {
    try {
      final messages = await _commsRemoteDataSource.getMessages(channelId);
      final queue = await _commsRemoteDataSource.getRadioQueue(channelId);
      if (_disposed ||
          generation != _channelGeneration ||
          _activeChannel?.channelId != channelId) {
        return;
      }
      _messages = [...messages]
        ..sort((left, right) => left.createdAt.compareTo(right.createdAt));
      _radioQueue = queue;
      _commsError = null;
      _notify();
    } catch (error) {
      if (_disposed ||
          generation != _channelGeneration ||
          _activeChannel?.channelId != channelId) {
        return;
      }
      _commsError = 'Could not refresh comms messages and queue: $error';
      _notify();
    }
    await _loadChannelParticipants(channelId, generation);
  }

  Future<void> _loadChannelParticipants(
    String channelId,
    int generation,
  ) async {
    if (_disposed ||
        generation != _channelGeneration ||
        _activeChannel?.channelId != channelId ||
        _participantsLoadingChannelId == channelId) {
      return;
    }
    _participantsLoadingChannelId = channelId;
    try {
      final participants = await _commsRemoteDataSource.getParticipants(
        channelId,
      );
      if (_disposed ||
          generation != _channelGeneration ||
          _activeChannel?.channelId != channelId) {
        return;
      }
      _channelParticipants = participants;
      _participantNamesError = null;
      _notify();
    } catch (error) {
      if (_disposed ||
          generation != _channelGeneration ||
          _activeChannel?.channelId != channelId) {
        return;
      }
      _participantNamesError = 'Could not load participant names: $error';
      _notify();
    } finally {
      if (_participantsLoadingChannelId == channelId) {
        _participantsLoadingChannelId = null;
      }
    }
  }

  Future<void> _connectChannelSocket(String channelId, int generation) async {
    if (_channelSocket != null &&
        _channelSocketChannelId == channelId &&
        _channelSocket!.connected) {
      return;
    }

    final token = await _tokenStorage.readAccessToken();
    if (_disposed ||
        generation != _channelGeneration ||
        _activeChannel?.channelId != channelId) {
      return;
    }
    if (token == null || token.isEmpty) {
      throw StateError('A signed-in access token is required for chat.');
    }

    _disconnectChannelSocket();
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
    _channelSocket = socket;
    _channelSocketChannelId = channelId;

    socket.on('connect', (_) {
      if (!_isCurrentChannelSocket(socket)) return;
      _commsError = null;
      _notify();
      unawaited(_loadCommsSnapshot(channelId, generation));
    });
    socket.on('comms.message_new', _handleCommsMessage);
    socket.on('comms.queue_updated', _handleRadioQueueUpdate);
    socket.on('comms.channel_closed', _handleIncidentChannelClosed);
    socket.on('connect_error', (error) {
      if (!_isCurrentChannelSocket(socket)) return;
      _commsError = 'Could not connect to the comms channel: $error';
      _notify();
    });
    socket.on('disconnect', (reason) {
      if (!_isCurrentChannelSocket(socket)) return;
      _commsError = 'Comms channel disconnected: $reason';
      _notify();
    });
    socket.connect();
  }

  bool _isCurrentChannelSocket(io.Socket socket) =>
      identical(socket, _channelSocket);

  void _disconnectChannelSocket() {
    final socket = _channelSocket;
    _channelSocket = null;
    _channelSocketChannelId = null;
    socket?.dispose();
  }

  void _handleCommsMessage(dynamic raw) {
    try {
      final json = _asMap(raw);
      if (json == null) {
        throw const FormatException('The comms message must be an object.');
      }
      final message = CommsMessage.fromJson(json);
      _appendCommsMessage(message);
      if (message.senderId != null &&
          participantNameFor(message.senderId) == null) {
        unawaited(
          _loadChannelParticipants(message.channelId, _channelGeneration),
        );
      }
    } on FormatException catch (error) {
      _commsError = error.message;
      _notify();
    }
  }

  void _handleIncidentChannelClosed(dynamic raw) {
    final payload = _asMap(raw);
    final channelId = payload?['channelId'] ?? payload?['channel_id'];
    final activeChannel = _activeChannel;
    if (activeChannel == null ||
        (channelId is String && channelId != activeChannel.channelId)) {
      return;
    }

    ++_channelGeneration;
    _isIncidentRoomChatOpen = false;
    _activeChannel = null;
    _selectedIncidentId = null;
    _messages = const [];
    _radioQueue = const [];
    _channelParticipants = const [];
    _participantNamesError = null;
    _commsError = null;
    _disconnectChannelSocket();
    if (_voiceCallKind == VoiceCallKind.incident &&
        _voiceCallState != VoiceCallState.disconnected) {
      unawaited(leaveVoiceCall());
    }
    _notify();
    unawaited(refreshIncidentRooms());
  }

  void _handleRadioQueueUpdate(dynamic raw) {
    if (raw is! List) {
      _commsError = 'The radio queue update must be a list.';
      _notify();
      return;
    }
    try {
      _radioQueue = raw
          .map((entry) {
            final json = _asMap(entry);
            if (json == null) {
              throw const FormatException('Invalid radio queue entry.');
            }
            return RadioQueueEntry.fromJson(json);
          })
          .toList(growable: false);
      _commsError = null;
      _notify();
    } on FormatException catch (error) {
      _commsError = error.message;
      _notify();
    }
  }

  void _appendCommsMessage(CommsMessage message) {
    if (_activeChannel?.channelId != message.channelId ||
        _messages.any((existing) => existing.id == message.id)) {
      return;
    }
    _messages = [..._messages, message]
      ..sort((left, right) => left.createdAt.compareTo(right.createdAt));
    _commsError = null;
    _notify();
  }

  Future<void> sendMessage(String text) async {
    final channelId = _activeChannel?.channelId;
    final content = text.trim();
    if (_disposed ||
        channelId == null ||
        content.isEmpty ||
        _isSendingMessage) {
      return;
    }

    _isSendingMessage = true;
    _commsError = null;
    _notify();
    try {
      final message = await _commsRemoteDataSource.sendMessage(
        channelId,
        content,
      );
      if (_disposed || _activeChannel?.channelId != channelId) return;
      _appendCommsMessage(message);
    } catch (error) {
      if (_disposed) return;
      _commsError = 'Could not send the message: $error';
    } finally {
      _isSendingMessage = false;
      _notify();
    }
  }

  Future<void> joinVoiceCall() async {
    final position = _position;
    if (_disposed ||
        position == null ||
        _voiceCallState != VoiceCallState.disconnected) {
      return;
    }

    final operation = ++_voiceOperation;
    _voiceCallKind = VoiceCallKind.social;
    _voiceCallState = VoiceCallState.joining;
    _voiceError = null;
    _notify();

    try {
      await _voiceService.requestMicrophonePermission();
      if (_disposed || operation != _voiceOperation) return;
      final profile = await _profileRemoteDataSource.getRiderProfile();
      if (_disposed || operation != _voiceOperation) return;
      final displayName =
          [profile.firstName, profile.middleName, profile.lastName]
              .whereType<String>()
              .map((name) => name.trim())
              .where((name) => name.isNotEmpty)
              .join(' ');
      if (displayName.isEmpty) {
        throw StateError(
          'Add your name to your rider profile before joining voice.',
        );
      }

      final credentials = await _commsRemoteDataSource.joinSocialVoiceRoom(
        latitude: position.latitude,
        longitude: position.longitude,
        displayName: displayName,
      );
      if (_disposed || operation != _voiceOperation) return;

      _voiceGeohash = credentials.geohash;
      _voiceDisplayName = displayName;
      await _connectVoicePresence(
        geohash: credentials.geohash,
        displayName: displayName,
        operation: operation,
      );
      if (_disposed || operation != _voiceOperation) return;

      await _voiceService.join(
        meetingId: credentials.meetingId,
        authToken: credentials.authToken,
      );
      if (_disposed || operation != _voiceOperation) {
        await _voiceService.leave();
        _disconnectVoicePresence();
        return;
      }

      _voiceCallState = VoiceCallState.joined;
      _isVoiceMuted = false;
      _voiceError = null;
    } catch (error) {
      if (_disposed || operation != _voiceOperation) return;
      _disconnectVoicePresence();
      _voiceCallState = VoiceCallState.disconnected;
      _voiceCallKind = null;
      _voiceError = 'Could not join voice: $error';
    } finally {
      if (!_disposed && operation == _voiceOperation) _notify();
    }
  }

  Future<void> toggleVoiceMute() async {
    if (_disposed ||
        _voiceCallState != VoiceCallState.joined ||
        _isVoiceActionInProgress) {
      return;
    }

    _isVoiceActionInProgress = true;
    _voiceError = null;
    _notify();
    try {
      _isVoiceMuted = await _voiceService.setMuted(!_isVoiceMuted);
    } catch (error) {
      _voiceError = 'Could not change microphone state: $error';
    } finally {
      _isVoiceActionInProgress = false;
      _notify();
    }
  }

  Future<void> leaveVoiceCall() async {
    if (_disposed ||
        _voiceCallState == VoiceCallState.disconnected ||
        _voiceCallState == VoiceCallState.leaving) {
      return;
    }

    if (_voiceCallState == VoiceCallState.joining) {
      ++_voiceOperation;
      _voiceCallState = VoiceCallState.disconnected;
      _voiceCallKind = null;
      _disconnectVoicePresence();
      _voiceDisplayName = null;
      _isVoiceMuted = false;
      _voiceError = null;
      _notify();
      return;
    }

    ++_voiceOperation;
    _voiceCallState = VoiceCallState.leaving;
    _voiceError = null;
    _notify();
    try {
      await _voiceService.leave();
    } catch (error) {
      _voiceError = 'Could not leave voice: $error';
    } finally {
      _disconnectVoicePresence();
      _voiceCallState = VoiceCallState.disconnected;
      _voiceCallKind = null;
      _voiceDisplayName = null;
      _isVoiceMuted = false;
      _isVoiceActionInProgress = false;
      _notify();
    }
  }

  Future<void> _connectVoicePresence({
    required String geohash,
    required String displayName,
    required int operation,
  }) async {
    final token = await _tokenStorage.readAccessToken();
    if (_disposed || operation != _voiceOperation) return;
    if (token == null || token.isEmpty) {
      throw const CommsConnectionException(
        'You must be signed in to join nearby voice.',
      );
    }

    _disconnectVoicePresence();
    _voiceGeohash = geohash;
    _voicePresenceError = null;
    final socket = io.io(
      NetworkSettings.socialVoiceSocketUrl,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .enableForceNew()
          .disableAutoConnect()
          .setAuth({'token': token})
          .setQuery({'geohash': geohash, 'displayName': displayName})
          .build(),
    );
    _voicePresenceSocket = socket;
    socket.on('connect', (_) {
      if (!_isCurrentVoicePresenceSocket(socket)) return;
      _voicePresenceError = null;
      _notify();
    });
    socket.on('voice.peer_joined', _handleVoicePeerJoined);
    socket.on('voice.peer_left', _handleVoicePeerLeft);
    socket.on('voice.room_state', _handleVoiceRoomState);
    socket.on('connect_error', (error) {
      if (!_isCurrentVoicePresenceSocket(socket)) return;
      _voicePresenceError = 'Nearby voice presence unavailable: $error';
      _notify();
    });
    socket.on('disconnect', (reason) {
      if (!_isCurrentVoicePresenceSocket(socket)) return;
      _voicePresenceError =
          'Nearby voice presence disconnected: ${reason ?? 'unknown reason'}';
      _notify();
    });
    socket.connect();
  }

  bool _isCurrentVoicePresenceSocket(io.Socket socket) =>
      !_disposed && identical(socket, _voicePresenceSocket);

  void _handleVoicePeerJoined(dynamic data) {
    final event = _asMap(data);
    final userId = event?['userId'];
    if (userId is! String || userId.isEmpty) {
      _voicePresenceError = 'Nearby voice sent an invalid peer update.';
      _notify();
      return;
    }
    if (!_voicePeers.containsKey(userId)) _voicePeerCount++;
    final displayName = event?['displayName'];
    _voicePeers[userId] = displayName is String && displayName.isNotEmpty
        ? displayName
        : 'Nearby rider';
    _notify();
  }

  void _handleVoicePeerLeft(dynamic data) {
    final event = _asMap(data);
    final userId = event?['userId'];
    if (userId is! String || userId.isEmpty) {
      _voicePresenceError = 'Nearby voice sent an invalid peer update.';
      _notify();
      return;
    }
    _voicePeers.remove(userId);
    if (_voicePeerCount > 0) _voicePeerCount--;
    _notify();
  }

  void _handleVoiceRoomState(dynamic data) {
    final event = _asMap(data);
    final peerCount = event?['peerCount'];
    if (peerCount is! num || !peerCount.isFinite || peerCount < 0) {
      _voicePresenceError = 'Nearby voice sent an invalid room state.';
      _notify();
      return;
    }
    _voicePeerCount = peerCount.toInt() > 0 ? peerCount.toInt() - 1 : 0;
    _notify();
  }

  void _disconnectVoicePresence() {
    final socket = _voicePresenceSocket;
    _voicePresenceSocket = null;
    socket?.dispose();
    _voiceGeohash = null;
    _voicePeerCount = 0;
    _voicePeers.clear();
    _voicePresenceError = null;
  }

  void _teardownSockets() {
    final gps = _gpsSocket;
    final incidents = _incidentsSocket;
    // Clear the references first so late events from these sockets are ignored.
    _gpsSocket = null;
    _incidentsSocket = null;
    _gpsUp = false;
    _incidentsUp = false;
    gps?.dispose();
    incidents?.dispose();
  }

  bool _isCurrent(io.Socket socket) =>
      identical(socket, _gpsSocket) || identical(socket, _incidentsSocket);

  void _handleSocketConnected(io.Socket socket) {
    if (_disposed || !_isCurrent(socket)) return;
    if (identical(socket, _gpsSocket)) {
      _gpsUp = true;
    } else {
      _incidentsUp = true;
    }
    if (_gpsUp && _incidentsUp) {
      _reconnectAttempt = 0;
      _connectionError = null;
      _setConnectionState(CommsConnectionState.connected);
      // The server needs our position to know who is "nearby".
      _sendLocation();
    }
  }

  void _handleSocketClosed(io.Socket socket, dynamic reason) {
    if (_disposed || !_isCurrent(socket)) return;
    _handleConnectionFailure(
      reason?.toString() ?? 'The Comms connection was closed.',
    );
  }

  void _handleConnectionFailure(String message) {
    if (_disposed) return;
    _teardownSockets();
    _connectionError = message;
    _connectionState = CommsConnectionState.disconnected;
    _notify();
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (_disposed || _reconnectTimer?.isActive == true) return;
    final seconds = 1 << _reconnectAttempt.clamp(0, 5);
    _reconnectAttempt++;
    _reconnectTimer = Timer(Duration(seconds: seconds), connect);
  }

  void _setConnectionState(CommsConnectionState state) {
    _connectionState = state;
    _notify();
  }

  // ---------------------------------------------------------------------
  // Incoming events
  // ---------------------------------------------------------------------

  void _handleSocketMessage(String eventName, dynamic message) {
    if (kLogCommsEvents && kDebugMode) {
      debugPrint('[comms] $eventName: $message');
    }
    try {
      final map = _asMap(message);
      if (map == null) {
        throw const FormatException('The Comms event must be a JSON object.');
      }
      _applyEvent(eventName, map);
    } on FormatException catch (error) {
      _connectionError = error.message;
      _notify();
    }
  }

  static Map<String, dynamic>? _asMap(dynamic value) {
    if (value is Map) {
      return value.map((k, v) => MapEntry(k.toString(), v));
    }
    if (value is List && value.isNotEmpty) return _asMap(value.first);
    if (value is String) {
      try {
        return _asMap(jsonDecode(value));
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  static const _upsertTypes = {'rider_upsert', 'rider_update', 'nearby_rider'};

  /// Incident statuses that mean "this is over" and should leave the map.
  static const _terminalStatuses = {
    'resolved',
    'closed',
    'cancelled',
    'canceled',
    'completed',
    'expired',
    'false alarm',
    'stood down',
    'stand down',
  };

  bool _isUpsertType(String type) => _upsertTypes.contains(type);

  void _applyEvent(String eventName, Map<String, dynamic> event) {
    final type = (event['type'] ?? event['event'] ?? eventName).toString();
    final payload = _asMap(event['data']) ?? event;

    if (type == 'gps-update' ||
        type == 'incident.tracking_updated' ||
        type == 'report.status_changed') {
      return;
    }

    if (type == 'incident.peer_nearby' || type == 'incident.wave_offer') {
      final incidentId = payload['incidentId'];
      if (incidentId is! String || incidentId.isEmpty) {
        throw const FormatException('A dispatch update has no incident ID.');
      }
      _upsert({
        ...payload,
        'id': incidentId,
        'status': payload['status'] ?? 'NEEDS_HELP',
        'needs_help': payload['needs_help'] ?? true,
        if (payload['distance_meters'] == null &&
            payload['distanceMeters'] != null)
          'distance_meters': payload['distanceMeters'],
        if (payload['location_label'] == null && payload['location'] == null)
          'location_label': payload['message']?.toString() ?? '',
        'updated_at':
            payload['updatedAt'] ??
            payload['updated_at'] ??
            DateTime.now().toIso8601String(),
      });
      _notify();
      return;
    }

    if (type == 'incident.peer_stand_down') {
      final incidentId = payload['incidentId'];
      if (incidentId is String) {
        _riders.remove(incidentId);
        _lastSeen.remove(incidentId);
        _peerResponseStatuses.remove(incidentId);
        _notify();
      }
      return;
    }

    if (type.startsWith('incident.')) {
      final incidentId = payload['incidentId'];
      if (incidentId is! String || incidentId.isEmpty) {
        throw const FormatException('An incident event has no incident ID.');
      }
      _upsert({
        ...payload,
        'id': incidentId,
        if (payload['distanceMeters'] != null)
          'distance_meters': payload['distanceMeters'],
      });
      _notify();
      if (type == 'incident.created' || type == 'incident.status_changed') {
        unawaited(refreshIncidentRooms());
      }
      if (type == 'incident.created' && _selectedIncidentId == null) {
        unawaited(_refreshActiveChannel(waitForCreation: true));
      } else if (type == 'incident.status_changed' &&
          _terminalStatuses.contains(
            NearbyRider.normalizeStatus(
              NearbyRider.rawStatus({'status': payload['status']}),
            ),
          ) &&
          _selectedIncidentId == incidentId) {
        ++_channelGeneration;
        _selectedIncidentId = null;
        _activeChannel = null;
        _isIncidentRoomChatOpen = false;
        _messages = const [];
        _radioQueue = const [];
        _channelParticipants = const [];
        _participantNamesError = null;
        _disconnectChannelSocket();
        if (_voiceCallKind == VoiceCallKind.incident &&
            _voiceCallState != VoiceCallState.disconnected) {
          unawaited(leaveVoiceCall());
        }
        unawaited(_refreshActiveChannel());
      }
      return;
    }

    switch (type) {
      case 'nearby_snapshot':
      case 'riders_snapshot':
        final riders = payload['riders'];
        if (riders is! List) {
          throw const FormatException('The rider snapshot has no riders list.');
        }
        _riders.clear();
        _lastSeen.clear();
        for (final item in riders) {
          final json = _asMap(item);
          if (json != null) _upsert(json);
        }
      case 'rider_removed':
      case 'nearby_rider_removed':
        final id = (payload['rider_id'] ?? payload['id'])?.toString();
        if (id != null) {
          _riders.remove(id);
          _lastSeen.remove(id);
        }
      case 'error':
        _connectionError =
            payload['message']?.toString() ?? 'Comms server error.';
      default:
        if (!_isUpsertType(type)) return;
        final rider = _asMap(payload['rider']);
        final incident = _asMap(payload['incident']);
        _upsert({...payload, ...?incident, ...?rider});
    }
    _notify();
  }

  /// Adds or updates one rider. Fields missing from a partial update keep
  /// their previous values instead of being wiped.
  void _upsert(Map<String, dynamic> json) {
    final incoming = NearbyRider.fromJson(json);
    if (incoming.id.isEmpty) {
      throw const FormatException('A rider update has no rider ID.');
    }

    final statusSent = NearbyRider.statusKeys.any(json.containsKey);
    if (statusSent &&
        _terminalStatuses.contains(
          NearbyRider.normalizeStatus(NearbyRider.rawStatus(json)),
        )) {
      _riders.remove(incoming.id);
      _lastSeen.remove(incoming.id);
      return;
    }

    _lastSeen[incoming.id] = DateTime.now();
    final existing = _riders[incoming.id];
    if (existing == null) {
      _riders[incoming.id] = incoming;
      _resolveIncidentAddress(incoming);
      return;
    }

    String? text(String value) => value.isEmpty ? null : value;
    _riders[incoming.id] = existing.copyWith(
      status: statusSent ? incoming.status : null,
      isCritical: statusSent ? incoming.isCritical : null,
      isNeedHelp: statusSent ? incoming.isNeedHelp : null,
      distance: text(incoming.distance),
      distanceMeters: incoming.distanceMeters,
      location: text(incoming.location),
      updatedAt: text(incoming.updatedAt),
      updatedAtTime: incoming.updatedAtTime,
      latitude: incoming.latitude,
      longitude: incoming.longitude,
      riderName: incoming.riderName,
      platform: incoming.platform,
      respondersInfo: incoming.respondersInfo,
      riderInfo: incoming.riderInfo,
      respondersSummary: incoming.respondersSummary,
      helpNeededText: incoming.helpNeededText,
      crashDetectionText: incoming.crashDetectionText,
    );
    _resolveIncidentAddress(_riders[incoming.id]!);
  }

  void _resolveIncidentAddress(NearbyRider rider) {
    if ((rider.location.isNotEmpty &&
            !NearbyRider.isCoordinateLabel(rider.location)) ||
        rider.latitude == null ||
        rider.longitude == null) {
      return;
    }
    final apiKey = dotenv.env['GOOGLE_MAPS_API_KEY']?.trim();
    if (apiKey == null ||
        apiKey.isEmpty ||
        apiKey == 'your_google_maps_api_key') {
      return;
    }
    final generation = (_geocodeGeneration[rider.id] ?? 0) + 1;
    _geocodeGeneration[rider.id] = generation;
    unawaited(_reverseGeocode(rider, apiKey, generation));
  }

  Future<void> _reverseGeocode(
    NearbyRider rider,
    String apiKey,
    int generation,
  ) async {
    final uri = Uri.https('maps.googleapis.com', '/maps/api/geocode/json', {
      'latlng': '${rider.latitude},${rider.longitude}',
      'key': apiKey,
    });
    try {
      final response = await http.get(uri).timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) {
        if (kDebugMode) {
          debugPrint('Reverse geocoding HTTP status: ${response.statusCode}');
        }
        return;
      }
      if (_disposed || _geocodeGeneration[rider.id] != generation) return;
      final result = _asMap(jsonDecode(response.body));
      if (result == null || result['status'] != 'OK') {
        if (kDebugMode) {
          debugPrint(
            'Reverse geocoding status: ${result?['status']}; '
            '${result?['error_message'] ?? ''}',
          );
        }
        return;
      }
      final results = result['results'];
      if (results is! List || results.isEmpty) return;
      final first = _asMap(results.first);
      final address = first?['formatted_address']?.toString();
      if (address == null || address.isEmpty) return;
      final current = _riders[rider.id];
      if (current == null ||
          (current.location.isNotEmpty &&
              !NearbyRider.isCoordinateLabel(current.location))) {
        return;
      }
      _riders[rider.id] = current.copyWith(location: address);
      _notify();
    } catch (error) {
      if (kDebugMode) debugPrint('Reverse geocoding failed: $error');
    }
  }

  void _pruneStale() {
    final cutoff = DateTime.now().subtract(_kStaleAfter);
    _riders.removeWhere((id, rider) {
      if (rider.isCritical || rider.isNeedHelp) return false;
      final seen = _lastSeen[id];
      return seen != null && seen.isBefore(cutoff);
    });
    _lastSeen.removeWhere((id, _) => !_riders.containsKey(id));
  }

  // ---------------------------------------------------------------------
  // Visible list (filter, distance, sort)
  // ---------------------------------------------------------------------

  void _notify() {
    if (_disposed) return;
    _visible = _computeVisible();
    notifyListeners();
  }

  List<NearbyRider> _computeVisible() {
    final me = _position;
    final entries = <({NearbyRider rider, double? meters})>[];

    for (final rider in _riders.values) {
      double? meters = rider.distanceMeters;
      if (me != null && rider.latitude != null && rider.longitude != null) {
        meters = Geolocator.distanceBetween(
          me.latitude,
          me.longitude,
          rider.latitude!,
          rider.longitude!,
        );
      }
      // Outside the ring: hide. Unknown distance: keep (better to show an
      // incident than to hide one).
      if (meters != null && meters > kNearbyRadiusMeters) continue;

      entries.add((
        rider: rider.copyWith(
          distance: meters == null ? null : NearbyRider.distanceLabel(meters),
          distanceMeters: meters,
          updatedAt: _updatedLabel(rider),
        ),
        meters: meters,
      ));
    }

    int rank(NearbyRider r) => r.isCritical
        ? 0
        : r.isNeedHelp
        ? 1
        : 2;
    entries.sort((a, b) {
      final byRank = rank(a.rider).compareTo(rank(b.rider));
      if (byRank != 0) return byRank;
      return (a.meters ?? double.infinity).compareTo(
        b.meters ?? double.infinity,
      );
    });

    return List.unmodifiable(entries.map((e) => e.rider));
  }

  String _updatedLabel(NearbyRider rider) {
    final time =
        rider.updatedAtTime ??
        (rider.updatedAt.isEmpty ? _lastSeen[rider.id] : null);
    if (time == null) return rider.updatedAt;
    final diff = DateTime.now().difference(time);
    if (diff.inMinutes < 1) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
    if (diff.inHours < 24) return '${diff.inHours} hr ago';
    return '${diff.inDays} d ago';
  }

  // ---------------------------------------------------------------------
  // Location
  // ---------------------------------------------------------------------

  Future<void> refreshLocation() async {
    _isLoadingLocation = true;
    _locationError = null;
    _notify();

    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw const LocationServiceDisabledException();
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied) {
        throw const PermissionDeniedException(
          'Location permission was denied.',
        );
      }
      if (permission == LocationPermission.deniedForever) {
        throw const PermissionDeniedException(
          'Location permission is permanently denied. Enable it in Settings.',
        );
      }
      _position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
      _startPositionStream();
      _sendLocation();
    } on LocationServiceDisabledException {
      _locationError = 'Turn on location services to center the map.';
    } on PermissionDeniedException catch (error) {
      _locationError = error.message;
    } on TimeoutException {
      _locationError = 'Location lookup timed out. Try again.';
    } catch (_) {
      _locationError = 'Could not get your location. Try again.';
    } finally {
      _isLoadingLocation = false;
      _notify();
    }
  }

  /// Keeps our position (and the server's idea of "nearby") up to date as the
  /// rider moves.
  void _startPositionStream() {
    if (_positionSub != null) return;
    _positionSub =
        Geolocator.getPositionStream(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            distanceFilter: 25, // metres
          ),
        ).listen((position) {
          _position = position;
          _sendLocation();
          _notify();
        }, onError: (_) {});
  }

  void _sendLocation() {
    final position = _position;
    if (position == null || _disposed) return;

    _locationUpdateQueue = _locationUpdateQueue.then((_) async {
      if (_disposed) return;
      try {
        await _locationRepository.updateDriverLocation(
          latitude: position.latitude,
          longitude: position.longitude,
          accuracyMeters: position.accuracy,
        );
        if (_disposed) return;
        _locationError = null;
      } on ApiException catch (error) {
        if (_disposed) return;
        _locationError =
            'Could not send GPS update (${error.statusCode}): ${error.message}';
      } catch (error) {
        if (_disposed) return;
        _locationError = 'Could not send GPS update: $error';
      }
      _notify();
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _disconnectVoicePresence();
    _voiceCallKind = null;
    if (_voiceCallState != VoiceCallState.disconnected) {
      ++_voiceOperation;
      _voiceCallState = VoiceCallState.disconnected;
      _voiceService.leave().catchError((Object error) {
        debugPrint('Could not leave RealtimeKit voice during disposal: $error');
      });
    }
    _reconnectTimer?.cancel();
    _ticker?.cancel();
    _positionSub?.cancel();
    _positionSub = null;
    _teardownSockets();
    _disconnectChannelSocket();
    _disconnectSocialChatSocket();
    super.dispose();
  }
}

enum VoiceCallState { disconnected, joining, joined, leaving }

class CommsConnectionException implements Exception {
  const CommsConnectionException(this.message);

  final String message;
}
