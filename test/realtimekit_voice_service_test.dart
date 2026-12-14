import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bantai_rider_app/data/services/realtimekit_voice_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('bantai/test_realtimekit_voice');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
  });

  test(
    'requests microphone access before joining the native voice SDK',
    () async {
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        if (call.method == 'requestMicrophonePermission') return true;
        if (call.method == 'join') return {'joined': true};
        throw MissingPluginException();
      });

      final service = RealtimeKitVoiceService(channel: channel);
      await service.requestMicrophonePermission();
      await service.join(
        meetingId: 'test-meeting-id',
        authToken: 'participant-token',
      );

      expect(calls.map((call) => call.method), [
        'requestMicrophonePermission',
        'join',
      ]);
      expect(calls.last.arguments, {
        'meetingId': 'test-meeting-id',
        'authToken': 'participant-token',
      });
    },
  );

  test('does not join when microphone permission is denied', () async {
    var joinAttempted = false;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'requestMicrophonePermission') return false;
      if (call.method == 'join') joinAttempted = true;
      return null;
    });

    await expectLater(
      RealtimeKitVoiceService(channel: channel).requestMicrophonePermission(),
      throwsA(isA<StateError>()),
    );
    expect(joinAttempted, isFalse);
  });
}
