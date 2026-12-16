import 'dart:async';
import 'dart:convert';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:bantai_rider_app/core/network/api_client.dart';
import 'package:bantai_rider_app/core/storage/auth_token_storage.dart';
import 'package:bantai_rider_app/domain/entities/auth_tokens.dart';

void main() {
  setUpAll(() async {
    await dotenv.load(fileName: '.env');
  });

  test(
    'concurrent 401s from separate clients share a single token refresh',
    () async {
      final storage = _MemoryAuthTokenStorage();
      final bothInitialRequestsReceived = Completer<void>();
      var initialRequests = 0;
      var refreshRequests = 0;

      final client = MockClient((request) async {
        if (request.url.path == '/auth/refresh') {
          refreshRequests++;
          await bothInitialRequestsReceived.future;
          return http.Response(
            jsonEncode({
              'accessToken': 'new-access-token',
              'refreshToken': 'new-refresh-token',
            }),
            200,
          );
        }

        if (request.headers['authorization'] == 'Bearer old-access-token') {
          initialRequests++;
          if (initialRequests == 2) bothInitialRequestsReceived.complete();
          return http.Response('{"message":"Unauthorized"}', 401);
        }

        return http.Response('{}', 200);
      });

      final firstClient = ApiClient(
        client: client,
        baseUrl: 'https://example.test',
        tokenStorage: storage,
      );
      final secondClient = ApiClient(
        client: client,
        baseUrl: 'https://example.test',
        tokenStorage: storage,
      );

      await Future.wait([
        firstClient.get('/first'),
        secondClient.get('/second'),
      ]);

      expect(initialRequests, 2);
      expect(refreshRequests, 1);
      expect(storage.accessToken, 'new-access-token');
      expect(storage.refreshToken, 'new-refresh-token');
    },
  );
}

class _MemoryAuthTokenStorage extends AuthTokenStorage {
  String accessToken = 'old-access-token';
  String refreshToken = 'old-refresh-token';

  @override
  Future<String?> readAccessToken() async => accessToken;

  @override
  Future<String?> readRefreshToken() async => refreshToken;

  @override
  Future<bool> readKeepSignedIn() async => true;

  @override
  Future<void> save(AuthTokens tokens, {required bool keepSignedIn}) async {
    accessToken = tokens.accessToken;
    refreshToken = tokens.refreshToken!;
  }
}
