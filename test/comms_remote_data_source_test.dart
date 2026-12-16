import 'dart:convert';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:bantai_rider_app/core/network/api_client.dart';
import 'package:bantai_rider_app/core/storage/auth_token_storage.dart';
import 'package:bantai_rider_app/data/datasources/comms_remote_data_source.dart';

void main() {
  setUpAll(() async {
    await dotenv.load(fileName: '.env');
  });

  test(
    'loads channel history and radio queue from the matching endpoints',
    () async {
      final requests = <http.Request>[];
      final dataSource = CommsRemoteDataSource(
        ApiClient(
          baseUrl: 'https://api.example.test',
          tokenStorage: _FakeAuthTokenStorage(),
          client: MockClient((request) async {
            requests.add(request);
            if (request.url.path == '/comms/active') {
              return http.Response(
                jsonEncode({
                  'channel_id': 'channel-1',
                  'incident_id': 'incident-1',
                  'channel_name': 'Incident 1',
                  'incident_status': 'EN_ROUTE',
                }),
                200,
              );
            }
            if (request.url.path == '/comms/channel-1/messages') {
              return http.Response(
                jsonEncode([
                  {
                    'id': 'message-1',
                    'channel_id': 'channel-1',
                    'sender_id': 'driver-1',
                    'type': 'text',
                    'content': 'I am nearby.',
                    'created_at': '2026-12-09T08:00:00.000Z',
                  },
                ]),
                200,
              );
            }
            if (request.url.path == '/comms/channel-1/radio/queue') {
              return http.Response(
                jsonEncode([
                  {
                    'queue_id': 'queue-1',
                    'user_id': 'driver-1',
                    'user_name': 'Rider',
                    'status': 'requested',
                    'requested_at': '2026-12-09T08:01:00.000Z',
                  },
                ]),
                200,
              );
            }
            return http.Response('not found', 404);
          }),
        ),
      );

      final channel = await dataSource.getActiveChannel();
      final messages = await dataSource.getMessages('channel-1');
      final queue = await dataSource.getRadioQueue('channel-1');

      expect(channel?.channelId, 'channel-1');
      expect(messages.single.content, 'I am nearby.');
      expect(queue.single.userName, 'Rider');
      expect(requests.map((request) => request.url.path), [
        '/comms/active',
        '/comms/channel-1/messages',
        '/comms/channel-1/radio/queue',
      ]);
    },
  );

  test('represents no active channel as null', () async {
    final dataSource = CommsRemoteDataSource(
      ApiClient(
        baseUrl: 'https://api.example.test',
        tokenStorage: _FakeAuthTokenStorage(),
        client: MockClient((_) async => http.Response('null', 200)),
      ),
    );

    expect(await dataSource.getActiveChannel(), isNull);
  });

  test('loads participant names from the channel roster endpoint', () async {
    http.Request? sentRequest;
    final dataSource = CommsRemoteDataSource(
      ApiClient(
        baseUrl: 'https://api.example.test',
        tokenStorage: _FakeAuthTokenStorage(),
        client: MockClient((request) async {
          sentRequest = request;
          return http.Response(
            jsonEncode([
              {
                'id': 'driver-1',
                'name': 'Juan Cruz',
                'avatar_url': null,
                'role': 'peer',
                'joined_at': '2026-12-09T08:00:00.000Z',
                'service_provider': null,
                'service_id': null,
                'rank': null,
                'agency': null,
                'command_center_id': null,
                'command_center_name': null,
              },
            ]),
            200,
          );
        }),
      ),
    );

    final participants = await dataSource.getParticipants('channel-1');

    expect(sentRequest?.url.path, '/comms/channel-1/participants');
    expect(participants.single.id, 'driver-1');
    expect(participants.single.name, 'Juan Cruz');
  });

  test('joins the social lounge using its channel endpoint', () async {
    http.Request? sentRequest;
    final dataSource = CommsRemoteDataSource(
      ApiClient(
        baseUrl: 'https://api.example.test',
        tokenStorage: _FakeAuthTokenStorage(),
        client: MockClient((request) async {
          sentRequest = request;
          return http.Response('{"success":true}', 200);
        }),
      ),
    );

    await dataSource.joinSocialChatLounge('channel-1');

    expect(sentRequest?.method, 'POST');
    expect(sentRequest?.url.path, '/social-comms/chat/channel-1/join');
    expect(jsonDecode(sentRequest!.body), isEmpty);
  });

  test('sends text messages to the active channel endpoint', () async {
    http.Request? sentRequest;
    final dataSource = CommsRemoteDataSource(
      ApiClient(
        baseUrl: 'https://api.example.test',
        tokenStorage: _FakeAuthTokenStorage(),
        client: MockClient((request) async {
          sentRequest = request;
          return http.Response(
            jsonEncode({
              'id': 'message-2',
              'channel_id': 'channel-1',
              'sender_id': 'driver-1',
              'type': 'text',
              'content': 'I am nearby.',
              'created_at': '2026-12-09T08:02:00.000Z',
            }),
            201,
          );
        }),
      ),
    );

    final message = await dataSource.sendMessage('channel-1', 'I am nearby.');

    expect(sentRequest?.method, 'POST');
    expect(sentRequest?.url.path, '/comms/channel-1/messages');
    expect(jsonDecode(sentRequest!.body), {'content': 'I am nearby.'});
    expect(message.id, 'message-2');
  });

  test('requests a geohash voice room using the rider location', () async {
    http.Request? sentRequest;
    final dataSource = CommsRemoteDataSource(
      ApiClient(
        baseUrl: 'https://api.example.test',
        tokenStorage: _FakeAuthTokenStorage(),
        client: MockClient((request) async {
          sentRequest = request;
          return http.Response(
            jsonEncode({
              'geohash': 'wdw4g2',
              'meetingId': 'meeting-1',
              'authToken': 'participant-token',
            }),
            201,
          );
        }),
      ),
    );

    final credentials = await dataSource.joinSocialVoiceRoom(
      latitude: 14.676,
      longitude: 121.0437,
      displayName: 'Rider Name',
    );

    expect(sentRequest?.method, 'POST');
    expect(sentRequest?.url.path, '/social-comms/voice/join');
    expect(jsonDecode(sentRequest!.body), {
      'latitude': 14.676,
      'longitude': 121.0437,
      'displayName': 'Rider Name',
    });
    expect(credentials.geohash, 'wdw4g2');
    expect(credentials.meetingId, 'meeting-1');
    expect(credentials.authToken, 'participant-token');
  });
}

class _FakeAuthTokenStorage extends AuthTokenStorage {
  @override
  Future<String?> readAccessToken() async => 'test-access-token';
}
