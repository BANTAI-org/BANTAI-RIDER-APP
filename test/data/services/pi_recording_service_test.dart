import 'dart:convert';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:bantai_rider_app/core/storage/auth_token_storage.dart';
import 'package:bantai_rider_app/data/services/pi_recording_service.dart';

void main() {
  setUpAll(() async {
    await dotenv.load(fileName: '.env');
  });

  test('sends rider and device identity when Pi recording starts', () async {
    final requests = <http.Request>[];
    final service = PiRecordingService(
      client: MockClient((request) async {
        requests.add(request);
        return http.Response('', 200);
      }),
      tokenStorage: _FakeAuthTokenStorage(),
      baseUrl: 'http://pi.local:8000',
      deviceIdProvider: () => 'BANTAI-PI-123',
    );
    addTearDown(service.dispose);

    await service.startRecording();

    expect(requests, hasLength(1));
    expect(requests.single.url.path, '/api/recording/start');
    expect(jsonDecode(requests.single.body), {
      'user_id': 'rider-123',
      'device_id': 'BANTAI-PI-123',
    });
  });

  test('sends session GPS to the Pi without forwarding an access token', () async {
    final requests = <http.Request>[];
    final service = PiRecordingService(
      client: MockClient((request) async {
        requests.add(request);
        return http.Response('', 200);
      }),
      tokenStorage: _FakeAuthTokenStorage(),
      baseUrl: 'http://pi.local:8000',
    );
    addTearDown(service.dispose);

    await service.updateSessionLocation(latitude: 14.5, longitude: 121.0);

    expect(jsonDecode(requests.single.body), {
      'user_id': 'rider-123',
      'latitude': 14.5,
      'longitude': 121.0,
    });
  });

  test('stops Pi recording without requiring a valid access token', () async {
    final requests = <http.Request>[];
    final service = PiRecordingService(
      client: MockClient((request) async {
        requests.add(request);
        return http.Response('', 200);
      }),
      tokenStorage: _FakeAuthTokenStorage(),
      baseUrl: 'http://pi.local:8000',
    );
    addTearDown(service.dispose);

    await service.stopRecording();

    expect(requests.single.url.path, '/api/recording/stop');
    expect(jsonDecode(requests.single.body), {'user_id': 'rider-123'});
  });
}

class _FakeAuthTokenStorage extends AuthTokenStorage {
  @override
  Future<String?> readUserId() async => 'rider-123';
}
