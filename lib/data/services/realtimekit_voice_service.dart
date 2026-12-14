import 'package:flutter/services.dart';

class RealtimeKitVoiceService {
  RealtimeKitVoiceService({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('bantai/realtimekit_voice');

  final MethodChannel _channel;

  Future<void> requestMicrophonePermission() async {
    final microphoneGranted = await _channel.invokeMethod<bool>(
      'requestMicrophonePermission',
    );
    if (microphoneGranted != true) {
      throw StateError('Microphone permission is required to join voice.');
    }
  }

  Future<void> join({
    required String meetingId,
    required String authToken,
  }) async {
    final response = await _channel.invokeMapMethod<String, dynamic>('join', {
      'meetingId': meetingId,
      'authToken': authToken,
    });
    if (response?['joined'] != true) {
      throw const FormatException('The voice SDK did not confirm the join.');
    }
  }

  Future<void> joinIncident({
    required String meetingId,
    required String authToken,
  }) => join(meetingId: meetingId, authToken: authToken);

  Future<bool> setMuted(bool muted) async {
    final response = await _channel.invokeMapMethod<String, dynamic>(
      'setMuted',
      {'muted': muted},
    );
    final mutedState = response?['muted'];
    if (mutedState is! bool) {
      throw const FormatException(
        'The voice SDK returned an invalid mute state.',
      );
    }
    return mutedState;
  }

  Future<void> leave() => _channel.invokeMethod<void>('leave');
}
