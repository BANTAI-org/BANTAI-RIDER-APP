import 'dart:convert';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:bantai_rider_app/core/network/api_client.dart';
import 'package:bantai_rider_app/core/storage/auth_token_storage.dart';
import 'package:bantai_rider_app/data/datasources/rider_remote_data_source.dart';

void main() {
  late http.Request request;

  setUpAll(() async {
    await dotenv.load(fileName: '.env');
  });

  RiderRemoteDataSource dataSource(http.Response response) {
    return RiderRemoteDataSource(
      ApiClient(
        client: MockClient((incoming) async {
          request = incoming;
          return response;
        }),
        baseUrl: 'https://api.example.test',
        tokenStorage: _FakeAuthTokenStorage(),
      ),
    );
  }

  test('hydrates the authenticated rider open incident list', () async {
    final incidents = await dataSource(
      http.Response(
        jsonEncode([
          {'id': 'incident-1', 'status': 'EN_ROUTE'},
        ]),
        200,
      ),
    ).getOpenIncidents();

    expect(request.method, 'GET');
    expect(request.url.path, '/incidents/all');
    expect(incidents.single.id, 'incident-1');
    expect(incidents.single.status, 'EN_ROUTE');
  });

  test('cancels the rider incident through the cancel endpoint', () async {
    await dataSource(http.Response('', 204)).cancelIncident('incident-1');

    expect(request.method, 'POST');
    expect(request.url.path, '/incidents/incident-1/cancel');
    expect(jsonDecode(request.body), isEmpty);
  });

  test(
    'updates driver location through the authenticated REST endpoint',
    () async {
      await dataSource(http.Response('', 204)).updateDriverLocation(
        latitude: 14.5,
        longitude: 121.0,
        accuracyMeters: 3.2,
      );

      expect(request.method, 'POST');
      expect(request.url.path, '/location/driver');
      expect(jsonDecode(request.body), {
        'latitude': 14.5,
        'longitude': 121.0,
        'accuracy_meters': 3.2,
      });
    },
  );
}

class _FakeAuthTokenStorage extends AuthTokenStorage {
  @override
  Future<String?> readAccessToken() async => 'test-access-token';
}
