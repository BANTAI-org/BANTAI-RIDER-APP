import 'package:flutter_test/flutter_test.dart';

import 'package:bantai_rider_app/core/constants/network_settings.dart';

void main() {
  test('normalizes a Pi base URL without retaining query or fragment', () {
    final baseUrl = NetworkSettings.normalizeBaseUrl(
      'http://bantai.local:8000?#',
    );

    expect(baseUrl, 'http://bantai.local:8000');
    expect(Uri.parse('$baseUrl/health').path, '/health');
  });
}
