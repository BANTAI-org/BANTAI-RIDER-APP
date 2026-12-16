import 'dart:convert';
import 'dart:developer' as developer;

import 'package:http/http.dart' as http;

import '../constants/network_settings.dart';
import '../storage/auth_token_storage.dart';
import '../../data/models/auth_tokens_model.dart';

class ApiClient {
  ApiClient({
    http.Client? client,
    AuthTokenStorage? tokenStorage,
    String? baseUrl,
  }) : _baseUrl = baseUrl ?? NetworkSettings.baseUrl,
       _client = client ?? http.Client(),
       _tokenStorage = tokenStorage ?? AuthTokenStorage();

  final http.Client _client;
  final AuthTokenStorage _tokenStorage;
  final String _baseUrl;
  static Future<bool>? _refreshInProgress;

  static Future<bool> refreshStoredSession() {
    final client = ApiClient();
    return client._refreshAccessToken().whenComplete(client.dispose);
  }

  Future<Map<String, String>> _headers(
    bool authenticated, {
    String? refreshToken,
  }) async {
    final accessToken = authenticated
        ? await _tokenStorage.readAccessToken()
        : null;
    return {
      'Content-Type': 'application/json',
      if (accessToken != null && accessToken.isNotEmpty)
        'Authorization': 'Bearer $accessToken',
      if (refreshToken != null && refreshToken.isNotEmpty)
        'Cookie': 'refresh_token=$refreshToken',
    };
  }

  Future<Map<String, dynamic>> get(
    String path, {
    bool authenticated = true,
  }) async {
    final response = await _send('GET', path, authenticated: authenticated);
    return _decodeResponse(response);
  }

  Future<Map<String, dynamic>> getWithQuery(
    String path,
    Map<String, String> query, {
    bool authenticated = true,
  }) async {
    final response = await _send(
      'GET',
      '$path?${Uri(queryParameters: query).query}',
      authenticated: authenticated,
    );
    return _decodeResponse(response);
  }

  Future<Map<String, dynamic>?> getNullableMap(
    String path, {
    bool authenticated = true,
  }) async {
    final response = await _send('GET', path, authenticated: authenticated);
    final decoded = _decodeResponseData(response);
    if (decoded == null) return null;
    if (decoded is! Map) {
      throw const FormatException('Expected a JSON object or null.');
    }
    return Map<String, dynamic>.from(decoded);
  }

  Future<List<Map<String, dynamic>>> getList(
    String path, {
    bool authenticated = true,
  }) async {
    final response = await _send('GET', path, authenticated: authenticated);
    final decoded = _decodeResponseData(response);
    if (decoded is! List) {
      throw const FormatException('Expected the response to be a JSON array.');
    }

    return decoded
        .map((item) {
          if (item is! Map) {
            throw const FormatException(
              'Expected each JSON array item to be an object.',
            );
          }
          return Map<String, dynamic>.from(item);
        })
        .toList(growable: false);
  }

  Future<Map<String, dynamic>> post(
    String path,
    Map<String, dynamic> body, {
    bool authenticated = true,
    String? refreshToken,
  }) async {
    final response = await _send(
      'POST',
      path,
      authenticated: authenticated,
      refreshToken: refreshToken,
      body: body,
    );
    return _decodeResponse(response);
  }

  Future<Map<String, dynamic>> patch(
    String path,
    Map<String, dynamic> body, {
    bool authenticated = true,
  }) async {
    final response = await _send(
      'PATCH',
      path,
      authenticated: authenticated,
      body: body,
    );
    return _decodeResponse(response);
  }

  Future<Map<String, dynamic>> put(
    String path,
    Map<String, dynamic> body, {
    bool authenticated = true,
  }) async {
    final response = await _send(
      'PUT',
      path,
      authenticated: authenticated,
      body: body,
    );
    return _decodeResponse(response);
  }

  Future<void> putBytes(
    String url,
    List<int> bytes, {
    required String contentType,
  }) async {
    final response = await _client
        .put(Uri.parse(url), headers: {'Content-Type': contentType}, body: bytes)
        .timeout(NetworkSettings.requestTimeout);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(response.statusCode, 'Image upload failed.');
    }
  }

  Future<Map<String, dynamic>> delete(
    String path, {
    bool authenticated = true,
  }) async {
    final response = await _send('DELETE', path, authenticated: authenticated);
    return _decodeResponse(response);
  }

  Future<http.Response> _send(
    String method,
    String path, {
    required bool authenticated,
    String? refreshToken,
    Map<String, dynamic>? body,
    bool retryAfterRefresh = true,
  }) async {
    final uri = Uri.parse('$_baseUrl$path');
    final headers = await _headers(authenticated, refreshToken: refreshToken);
    Future<http.Response> send() {
      final encodedBody = body == null ? null : jsonEncode(body);
      switch (method) {
        case 'GET':
          return _client.get(uri, headers: headers);
        case 'POST':
          return _client.post(uri, headers: headers, body: encodedBody);
        case 'PATCH':
          return _client.patch(uri, headers: headers, body: encodedBody);
        case 'PUT':
          return _client.put(uri, headers: headers, body: encodedBody);
        case 'DELETE':
          return _client.delete(uri, headers: headers);
        default:
          throw ArgumentError.value(method, 'method');
      }
    }

    var response = await send().timeout(NetworkSettings.requestTimeout);
    if (authenticated &&
        retryAfterRefresh &&
        response.statusCode == 401 &&
        path != NetworkSettings.refreshPath) {
      if (await _refreshAccessToken()) {
        response = await _send(
          method,
          path,
          authenticated: authenticated,
          refreshToken: refreshToken,
          body: body,
          retryAfterRefresh: false,
        );
      }
    }
    return response;
  }

  Future<bool> _refreshAccessToken() async {
    final running = _refreshInProgress;
    if (running != null) return running;

    final refresh = _performRefresh();
    _refreshInProgress = refresh;
    try {
      return await refresh;
    } finally {
      if (identical(_refreshInProgress, refresh)) {
        _refreshInProgress = null;
      }
    }
  }

  Future<bool> _performRefresh() async {
    try {
      final token = await _tokenStorage.readRefreshToken();
      if (token == null || token.isEmpty) return false;
      final response = await _client
          .post(
            Uri.parse('$_baseUrl${NetworkSettings.refreshPath}'),
            headers: await _headers(false, refreshToken: token),
            body: '{}',
          )
          .timeout(NetworkSettings.requestTimeout);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        developer.log(
          'Access-token refresh failed with HTTP ${response.statusCode}.',
          name: 'ApiClient',
        );
        return false;
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException(
          'Expected refreshed tokens as a JSON object.',
        );
      }
      final tokens = AuthTokensModel.fromJson(decoded);
      await _tokenStorage.save(
        tokens,
        keepSignedIn: await _tokenStorage.readKeepSignedIn(),
      );
      return true;
    } catch (error, stackTrace) {
      developer.log(
        'Could not refresh the access token.',
        name: 'ApiClient',
        error: error,
        stackTrace: stackTrace,
      );
      return false;
    }
  }

  Map<String, dynamic> _decodeResponse(http.Response response) {
    final decoded = _decodeResponseData(response);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Expected the response to be a JSON object.');
    }
    return decoded;
  }

  dynamic _decodeResponseData(http.Response response) {
    final decoded = response.body.isEmpty
        ? <String, dynamic>{}
        : jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = decoded is Map ? decoded['message']?.toString() : null;
      throw ApiException(response.statusCode, message ?? 'The request failed.');
    }
    return decoded;
  }

  void dispose() => _client.close();
}

class ApiException implements Exception {
  const ApiException(this.statusCode, this.message);

  final int statusCode;
  final String message;

  @override
  String toString() => message;
}
