import 'dart:convert';

import 'package:http/http.dart' as http;

import '../constants/network_settings.dart';
import '../storage/auth_token_storage.dart';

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
    final response = await _client
        .get(
          Uri.parse('$_baseUrl$path'),
          headers: await _headers(authenticated),
        )
        .timeout(NetworkSettings.requestTimeout);

    return _decodeResponse(response);
  }

  Future<Map<String, dynamic>?> getNullableMap(
    String path, {
    bool authenticated = true,
  }) async {
    final response = await _client
        .get(
          Uri.parse('$_baseUrl$path'),
          headers: await _headers(authenticated),
        )
        .timeout(NetworkSettings.requestTimeout);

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
    final response = await _client
        .get(
          Uri.parse('$_baseUrl$path'),
          headers: await _headers(authenticated),
        )
        .timeout(NetworkSettings.requestTimeout);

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
    final response = await _client
        .post(
          Uri.parse('$_baseUrl$path'),
          headers: await _headers(authenticated, refreshToken: refreshToken),
          body: jsonEncode(body),
        )
        .timeout(NetworkSettings.requestTimeout);

    return _decodeResponse(response);
  }

  Future<Map<String, dynamic>> patch(
    String path,
    Map<String, dynamic> body, {
    bool authenticated = true,
  }) async {
    final response = await _client
        .patch(
          Uri.parse('$_baseUrl$path'),
          headers: await _headers(authenticated),
          body: jsonEncode(body),
        )
        .timeout(NetworkSettings.requestTimeout);

    return _decodeResponse(response);
  }

  Future<Map<String, dynamic>> put(
    String path,
    Map<String, dynamic> body, {
    bool authenticated = true,
  }) async {
    final response = await _client
        .put(
          Uri.parse('$_baseUrl$path'),
          headers: await _headers(authenticated),
          body: jsonEncode(body),
        )
        .timeout(NetworkSettings.requestTimeout);

    return _decodeResponse(response);
  }

  Future<Map<String, dynamic>> delete(
    String path, {
    bool authenticated = true,
  }) async {
    final response = await _client
        .delete(
          Uri.parse('$_baseUrl$path'),
          headers: await _headers(authenticated),
        )
        .timeout(NetworkSettings.requestTimeout);

    return _decodeResponse(response);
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
