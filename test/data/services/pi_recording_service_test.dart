import 'dart:convert';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:bantai_rider_app/core/storage/auth_token_storage.dart';
import 'package:bantai_rider_app/data/services/pi_recording_service.dart';
import 'package:bantai_rider_app/domain/entities/auth_tokens.dart';
import 'package:bantai_rider_app/domain/repositories/auth_repository.dart';

void main() {
  setUpAll(() async {
    await dotenv.load(fileName: '.env');
  });

  test('sends rider and device identity when Pi recording starts', () async {
    final requests = <http.Request>[];
    final accessToken = _testAccessToken();
    final service = PiRecordingService(
      client: MockClient((request) async {
        requests.add(request);
        return http.Response('', 200);
      }),
      tokenStorage: _FakeAuthTokenStorage(accessToken),
      baseUrl: 'http://pi.local:8000',
      deviceIdProvider: () => 'BANTAI-PI-123',
    );
    addTearDown(service.dispose);

    await service.startRecording();
    await service.refreshSessionToken();

    expect(requests, hasLength(2));
    expect(requests.first.url.path, '/api/recording/start');
    expect(jsonDecode(requests.first.body), {
      'user_id': 'rider-123',
      'access_token': accessToken,
      'device_id': 'BANTAI-PI-123',
    });
    expect(requests.last.url.path, '/api/session/token');
    expect(jsonDecode(requests.last.body)['access_token'], accessToken);
  });

  test(
    'refreshes an expiring rider JWT before forwarding it to the Pi',
    () async {
      final expiredSoonToken = _testAccessToken(
        expiresIn: const Duration(seconds: 30),
      );
      final refreshedToken = _testAccessToken(
        expiresIn: const Duration(hours: 1),
      );
      final requests = <http.Request>[];
      final authRepository = _FakeAuthRepository(
        AuthTokens(accessToken: refreshedToken),
      );
      final service = PiRecordingService(
        client: MockClient((request) async {
          requests.add(request);
          return http.Response('', 200);
        }),
        tokenStorage: _FakeAuthTokenStorage(expiredSoonToken),
        authRepository: authRepository,
        baseUrl: 'http://pi.local:8000',
      );
      addTearDown(service.dispose);

      await service.startRecording();

      expect(authRepository.refreshRequests, 1);
      expect(authRepository.lastRefreshToken, 'refresh-token');
      expect(jsonDecode(requests.single.body)['access_token'], refreshedToken);
    },
  );

  test('stops Pi recording without requiring a valid access token', () async {
    final requests = <http.Request>[];
    final service = PiRecordingService(
      client: MockClient((request) async {
        requests.add(request);
        return http.Response('', 200);
      }),
      tokenStorage: _FakeAuthTokenStorage(null),
      baseUrl: 'http://pi.local:8000',
    );
    addTearDown(service.dispose);

    await service.stopRecording();

    expect(requests.single.url.path, '/api/recording/stop');
    expect(jsonDecode(requests.single.body), {'user_id': 'rider-123'});
  });
}

class _FakeAuthTokenStorage extends AuthTokenStorage {
  _FakeAuthTokenStorage(this.accessToken);

  final String? accessToken;

  @override
  Future<String?> readUserId() async => 'rider-123';

  @override
  Future<String?> readAccessToken() async => accessToken;

  @override
  Future<String?> readRefreshToken() async => 'refresh-token';
}

class _FakeAuthRepository implements AuthRepository {
  _FakeAuthRepository(this.tokens);

  final AuthTokens tokens;
  int refreshRequests = 0;
  String? lastRefreshToken;

  @override
  Future<AuthTokens> refresh({required String refreshToken}) async {
    refreshRequests++;
    lastRefreshToken = refreshToken;
    return tokens;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

String _testAccessToken({Duration expiresIn = const Duration(hours: 1)}) {
  final expiry = DateTime.now().add(expiresIn).millisecondsSinceEpoch ~/ 1000;
  final payload = base64Url
      .encode(utf8.encode(jsonEncode({'sub': 'rider-123', 'exp': expiry})))
      .replaceAll('=', '');
  return 'header.$payload.signature';
}
