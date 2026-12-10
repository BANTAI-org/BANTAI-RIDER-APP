import 'dart:convert';
import 'dart:async';

import 'package:http/http.dart' as http;

import '../../core/constants/network_settings.dart';
import '../../core/storage/auth_token_storage.dart';
import '../../domain/entities/pi_clip_data.dart';

class PiRecordingService {
  PiRecordingService({
    http.Client? client,
    AuthTokenStorage? tokenStorage,
    this._baseUrl,
    this._baseUrlCandidatesProvider,
    this._deviceIdProvider,
  }) : _client = client ?? http.Client(),
       _tokenStorage = tokenStorage ?? AuthTokenStorage();

  final http.Client _client;
  final AuthTokenStorage _tokenStorage;
  final String? _baseUrl;
  final List<String> Function()? _baseUrlCandidatesProvider;
  final String? Function()? _deviceIdProvider;

  Future<void> startRecording() {
    final deviceId = _deviceIdProvider?.call()?.trim();
    return _sendCommand(
      '/api/recording/start',
      extraBody: {
        if (deviceId != null && deviceId.isNotEmpty) 'device_id': deviceId,
      },
    );
  }

  Future<void> stopRecording() => _sendCommand('/api/recording/stop');

  Future<void> updateSessionLocation({
    required double latitude,
    required double longitude,
  }) => _sendCommand(
    '/api/session/location',
    extraBody: {'latitude': latitude, 'longitude': longitude},
  );

  Future<List<PiClipData>> fetchClips() async {
    final baseUrls = await _getValidBaseUrls();
    Object? lastError;

    for (final baseUrl in baseUrls) {
      try {
        final response = await _client
            .get(Uri.parse('$baseUrl/api/clips'))
            .timeout(const Duration(seconds: 5));

        if (response.statusCode >= 200 && response.statusCode < 300) {
          final payload = jsonDecode(response.body);
          if (payload is Map<String, dynamic>) {
            final clips = payload['clips'];
            if (clips is List) {
              return clips
                  .whereType<Map<String, dynamic>>()
                  .map((json) => PiClipData.fromJson(json))
                  .toList();
            }
          }
        }
        lastError = 'Failed to fetch clips: ${response.statusCode}';
      } on TimeoutException catch (e) {
        lastError = e;
      } on http.ClientException catch (e) {
        lastError = e;
      } on FormatException catch (e) {
        lastError = e;
      }
    }

    throw PiRecordingException(
      'Could not fetch clips from Pi: $lastError',
    );
  }

  Future<String> getClipStreamUrl(String filename) async {
    final baseUrls = await _getValidBaseUrls();
    if (baseUrls.isEmpty) {
      throw PiRecordingException('No valid Pi URL available');
    }
    return '${baseUrls.first}/api/clips/$filename/stream';
  }

  Future<void> deleteClip(String filename) async {
    final baseUrls = await _getValidBaseUrls();
    Object? lastError;

    for (final baseUrl in baseUrls) {
      try {
        final response = await _client
            .delete(Uri.parse('$baseUrl/api/clips/$filename'))
            .timeout(const Duration(seconds: 5));

        if (response.statusCode >= 200 && response.statusCode < 300) {
          return;
        }
        if (response.statusCode == 404) {
          throw PiRecordingException('Clip not found');
        }
        lastError = 'Failed to delete clip: ${response.statusCode}';
      } on TimeoutException catch (e) {
        lastError = e;
      } on http.ClientException catch (e) {
        lastError = e;
      }
    }

    throw PiRecordingException(
      'Could not delete clip from Pi: $lastError',
    );
  }

  Future<void> _sendCommand(
    String path, {
    Map<String, Object?> extraBody = const {},
  }) async {
    final userId = await _tokenStorage.readUserId();
    if (userId == null || userId.trim().isEmpty) {
      throw StateError('No signed-in user ID is available for Pi recording.');
    }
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

  Future<List<String>> _getValidBaseUrls() async {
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
    return baseUrls;
  }

  void dispose() => _client.close();
}

class PiRecordingException implements Exception {
  const PiRecordingException(this.message);

  final String message;

  @override
  String toString() => message;
}
