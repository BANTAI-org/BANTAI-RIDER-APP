import 'dart:convert';
import 'dart:async';

import 'package:http/http.dart' as http;

import '../../core/constants/network_settings.dart';
import '../../core/storage/auth_token_storage.dart';
import '../../domain/repositories/auth_repository.dart';

class PiRecordingService {
  PiRecordingService({
    http.Client? client,
    AuthTokenStorage? tokenStorage,
    AuthRepository? authRepository,
    String? baseUrl,
    List<String> Function()? baseUrlCandidatesProvider,
    String? Function()? deviceIdProvider,
  }) : _client = client ?? http.Client(),
       _tokenStorage = tokenStorage ?? AuthTokenStorage(),
       _authRepository = authRepository,
       _baseUrl = baseUrl,
       _baseUrlCandidatesProvider = baseUrlCandidatesProvider,
       _deviceIdProvider = deviceIdProvider;

  final http.Client _client;
  final AuthTokenStorage _tokenStorage;
  final AuthRepository? _authRepository;
  final String? _baseUrl;
  final List<String> Function()? _baseUrlCandidatesProvider;
  final String? Function()? _deviceIdProvider;
  Future<String>? _accessTokenTask;

  Future<void> startRecording() {
    final deviceId = _deviceIdProvider?.call()?.trim();
    return _sendCommand(
      '/api/recording/start',
      extraBody: {
        if (deviceId != null && deviceId.isNotEmpty) 'device_id': deviceId,
      },
    );
  }

  Future<void> stopRecording() =>
      _sendCommand('/api/recording/stop', includeAccessToken: false);

  Future<void> refreshSessionToken() => _sendCommand('/api/session/token');

  Future<void> updateSessionLocation({
    required double latitude,
    required double longitude,
  }) => _sendCommand(
    '/api/session/location',
    extraBody: {'latitude': latitude, 'longitude': longitude},
  );

  Future<void> _sendCommand(
    String path, {
    Map<String, Object?> extraBody = const {},
    bool includeAccessToken = true,
  }) async {
    final userId = await _tokenStorage.readUserId();
    if (userId == null || userId.trim().isEmpty) {
      throw StateError('No signed-in user ID is available for Pi recording.');
    }
    final accessToken = includeAccessToken ? await _getAccessToken() : null;

    final candidates = <String>[
      ...?_baseUrlCandidatesProvider?.call(),
      if (_baseUrl != null) _baseUrl,
      NetworkSettings.piCameraBaseUrl,
      NetworkSettings.raspberryBaseUrl,
      'http://192.168.4.1:8000',
      'http://192.168.43.1:8000',
      'http://192.168.137.1:8000',
    ];
    final baseUrls = <String>[];
    for (final candidate in candidates) {
      final normalized = NetworkSettings.normalizeBaseUrl(candidate);
      if (normalized != null && !baseUrls.contains(normalized)) {
        baseUrls.add(normalized);
      }
    }
    if (baseUrls.isEmpty) {
      throw StateError('No valid Pi camera base URL exists.');
    }
    
    Object? lastConnectionError;
    for (final baseUrl in baseUrls) {
      try {
        final response = await _client
            .post(
              Uri.parse('$baseUrl$path'),
              headers: const {'Content-Type': 'application/json'},
              body: jsonEncode({
                'user_id': userId.trim(),
                if (accessToken != null) 'access_token': accessToken,
                ...extraBody,
              }),
            )
            .timeout(const Duration(seconds: 3));

        if (response.statusCode < 200 || response.statusCode >= 300) {
          var detail = response.body;
          try {
            final payload = jsonDecode(response.body);
            if (payload is Map<String, dynamic>) {
              detail = payload['detail']?.toString() ?? response.body;
            }
          } on FormatException {
            // Keep the response body as the error detail when it is not JSON.
          }
          throw PiRecordingException(
            'Pi recording request failed (${response.statusCode}): $detail',
          );
        }
        return;
      } on TimeoutException catch (error) {
        lastConnectionError = error;
      } on http.ClientException catch (error) {
        lastConnectionError = error;
      }
    }

    throw PiRecordingException(
      'Could not reach Pi recording service at ${baseUrls.length} candidate URLs: $lastConnectionError',
    );
  }

  Future<String> _getAccessToken() {
    final activeTask = _accessTokenTask;
    if (activeTask != null) return activeTask;

    final task = _loadAccessToken();
    _accessTokenTask = task;
    return task.whenComplete(() {
      if (identical(_accessTokenTask, task)) {
        _accessTokenTask = null;
      }
    });
  }

  Future<String> _loadAccessToken() async {
    final accessToken = await _tokenStorage.readAccessToken();
    if (accessToken == null || accessToken.trim().isEmpty) {
      throw StateError('No signed-in access token is available for Pi recording.');
    }

    if (!_expiresWithinRefreshWindow(accessToken)) return accessToken;

    final refreshToken = await _tokenStorage.readRefreshToken();
    if (refreshToken == null || refreshToken.trim().isEmpty) {
      throw StateError('No refresh token is available for the active ride.');
    }
    final authRepository = _authRepository;
    if (authRepository == null) {
      throw StateError('Cannot refresh the rider access token for the active ride.');
    }

    final refreshedTokens = await authRepository.refresh(
      refreshToken: refreshToken,
    );
    if (refreshedTokens.accessToken.trim().isEmpty) {
      throw StateError('The authentication service returned an empty access token.');
    }
    return refreshedTokens.accessToken;
  }

  bool _expiresWithinRefreshWindow(String token) {
    final parts = token.split('.');
    if (parts.length != 3) {
      throw const FormatException('The access token is not a valid JWT.');
    }

    final payload = jsonDecode(
      utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
    );
    if (payload is! Map<String, dynamic> || payload['exp'] is! num) {
      throw const FormatException('The access token has no valid expiry.');
    }
    final expirySeconds = (payload['exp'] as num).toDouble();
    final expiry = DateTime.fromMillisecondsSinceEpoch(
      (expirySeconds * 1000).round(),
      isUtc: true,
    );
    return expiry.isBefore(
      DateTime.now().toUtc().add(const Duration(minutes: 2)),
    );
  }

  void dispose() => _client.close();
}

class PiRecordingException implements Exception {
  const PiRecordingException(this.message);

  final String message;

  @override
  String toString() => message;
}
