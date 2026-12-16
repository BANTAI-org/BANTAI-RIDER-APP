import 'package:flutter_dotenv/flutter_dotenv.dart';

class NetworkSettings {
  const NetworkSettings._();

  static String get baseUrl => _required('API_BASE_URL');

  static String get piCameraBaseUrl {
    final value = dotenv.env['PI_CAMERA_BASE_URL']?.trim();
    return value == null || value.isEmpty ? raspberryBaseUrl : value;
  }

  static Duration get requestTimeout => Duration(
    seconds: int.tryParse(dotenv.env['API_TIMEOUT_SECONDS'] ?? '') ?? 15,
  );

  static String get raspberryBaseUrl {
    final configured = dotenv.env['RASPBERRY_BASE_URL']?.trim();
    if (configured == null || configured.isEmpty) {
      return 'http://bantai.local:8000';
    }

    return normalizeBaseUrl(configured) ?? 'http://bantai.local:8000';
  }

  static String? normalizeBaseUrl(String value) {
    final uri = Uri.tryParse(value);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) return null;

    return Uri(
      scheme: uri.scheme,
      userInfo: uri.userInfo,
      host: uri.host,
      port: uri.hasPort ? uri.port : null,
    ).toString();
  }

  static String get commsSocketBaseUrl {
    final configured = dotenv.env['COMMS_WEBSOCKET_URL']?.trim();
    final source = configured != null && configured.isNotEmpty
        ? configured
        : baseUrl;
    final uri = Uri.parse(source);
    final scheme = uri.scheme == 'wss'
        ? 'https'
        : uri.scheme == 'ws'
        ? 'http'
        : uri.scheme;
    return Uri(
      scheme: scheme,
      userInfo: uri.userInfo,
      host: uri.host,
      port: uri.hasPort ? uri.port : null,
    ).toString().replaceFirst(RegExp(r'/$'), '');
  }

  static const String signInPath = '/auth/local/signin';
  static const String healthPath = '/health';
  static const String googleSignInPath = '/auth/google';
  static const String driverRegistrationPath = '/drivers/register';
  static const String devicePairPath = '/devices/pair';
  static const String refreshPath = '/auth/refresh';
  static const String logoutPath = '/auth/logout';
  static const String otpSendPath = '/sms/otp/send';
  static const String otpVerificationSignupPath = '/sms/otp/verify';
  static const String forgotPasswordRequestPath =
      '/drivers/forgot-password/request';
  static const String forgotPasswordVerifyPath =
      '/drivers/forgot-password/verify';
  static const String forgotPasswordResetPath =
      '/drivers/forgot-password/reset';

  // Profile endpoints
  static const String profilePath = '/drivers';
  static const String profileUpdatePath = '/drivers/profile';
  static const String sosBroadcastPath = '/profile/sos-broadcast';
  static const String emergencyContactsPath = '/profile/emergency-contacts';
  static const String linkGooglePath = '/auth/google/link';
  static const String incidentsPath = '/incidents';
  static const String manualSosPath = incidentsPath;
  static const String openIncidentsPath = '$incidentsPath/all';
  static const String activeCommsChannelPath = '/comms/active';
  static String incidentCommsJoinPath(String incidentId) =>
      '/comms/${Uri.encodeComponent(incidentId)}/join';
    static String incidentPeerResponsePath(String incidentId) =>
      '/incidents/${Uri.encodeComponent(incidentId)}/peer-response';
  static String commsRadioRequestPath(String channelId) =>
      '/comms/${Uri.encodeComponent(channelId)}/radio/request';
  static String commsRadioReleasePath(String channelId) =>
      '/comms/${Uri.encodeComponent(channelId)}/radio/release';
  static const String socialVoiceJoinPath = '/social-comms/voice/join';
  static const String socialChatLoungePath = '/social-comms/chat/my-lounge';
  static String socialChatJoinPath(String channelId) =>
      '/social-comms/chat/${Uri.encodeComponent(channelId)}/join';
  static String socialChatMessagesPath(String channelId) =>
      '/social-comms/chat/${Uri.encodeComponent(channelId)}/messages';
  static String commsMessagesPath(String channelId) =>
      '/comms/${Uri.encodeComponent(channelId)}/messages';
  static String commsParticipantsPath(String channelId) =>
      '/comms/${Uri.encodeComponent(channelId)}/participants';
  static String commsRadioQueuePath(String channelId) =>
      '/comms/${Uri.encodeComponent(channelId)}/radio/queue';
  static const String shiftStatusPath = '/shift';
  static String cancelIncidentPath(String incidentId) =>
      '$incidentsPath/${Uri.encodeComponent(incidentId)}/cancel';

  static const String incidentSocketNamespace = '/incidents';
  static const String gpsSocketNamespace = '/gps';
  static const String commsSocketNamespace = '/comms';
  static const String socialCommsSocketNamespace = '/social-comms';
  static const String socialVoiceSocketNamespace = '/social-voice';
  static String get incidentSocketUrl =>
      '$commsSocketBaseUrl$incidentSocketNamespace';
  static String get gpsSocketUrl => '$commsSocketBaseUrl$gpsSocketNamespace';
  static String get commsSocketUrl =>
      '$commsSocketBaseUrl$commsSocketNamespace';
  static String get socialCommsSocketUrl =>
      '$commsSocketBaseUrl$socialCommsSocketNamespace';
  static String get socialVoiceSocketUrl =>
      '$commsSocketBaseUrl$socialVoiceSocketNamespace';

  static String _required(String key) {
    final value = dotenv.env[key]?.trim();
    if (value == null || value.isEmpty) {
      throw StateError('$key is missing from .env');
    }
    return value;
  }

  // Duty endpoints
  static const String changeDutyPath = '/drivers/duty';
  static const String distanceTelemetryPath = '/drivers/telemetry/distance';
  static const String driverLocationPath = '/location/driver';
}
