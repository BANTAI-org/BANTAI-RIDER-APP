import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:bantai_rider_app/core/network/api_client.dart';
import 'package:bantai_rider_app/core/storage/auth_token_storage.dart';
import 'package:bantai_rider_app/features/home/controllers/scan_controller.dart';

void main() {
  test('uses a low-frequency Pi health polling interval', () {
    expect(ScanController.piHealthCheckInterval, const Duration(seconds: 30));
  });

  test(
    'pairs provisioned Pi using the signed-in driver and hardware serial',
    () async {
      final tokenStorage = _FakeAuthTokenStorage('driver-123');
      final apiClient = _CapturingApiClient(tokenStorage);
      final controller = ScanController(
        apiClient: apiClient,
        tokenStorage: tokenStorage,
      );

      await controller.pairFromQr(
        jsonEncode({
          'version': 1,
          'device_id': 'BANTAI-pi-123',
          'ble_service_uuid': 'service-uuid',
          'public_key': 'public-key',
          'key_fingerprint': 'fingerprint',
          'setup_token': 'setup-token',
        }),
      );

      expect(await controller.pairProvisionedDevice(), isTrue);
      expect(apiClient.path, '/devices/pair');
      expect(apiClient.body, {
        'hardwareSerial': 'BANTAI-pi-123',
        'driverId': 'driver-123',
      });

      controller.dispose();
    },
  );
}

class _FakeAuthTokenStorage extends AuthTokenStorage {
  _FakeAuthTokenStorage(this.userId);

  final String userId;

  @override
  Future<String?> readUserId() async => userId;
}

class _CapturingApiClient extends ApiClient {
  _CapturingApiClient(AuthTokenStorage tokenStorage)
    : super(baseUrl: 'https://api.example.test', tokenStorage: tokenStorage);

  String? path;
  Map<String, dynamic>? body;

  @override
  Future<Map<String, dynamic>> post(
    String path,
    Map<String, dynamic> body, {
    bool authenticated = true,
    String? refreshToken,
  }) async {
    this.path = path;
    this.body = body;
    return {};
  }
}
