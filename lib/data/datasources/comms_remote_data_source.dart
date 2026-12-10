import '../../core/constants/network_settings.dart';
import '../../core/network/api_client.dart';
import '../../domain/entities/comms_data.dart';

class CommsRemoteDataSource {
  const CommsRemoteDataSource(this._api);

  final ApiClient _api;

  Future<ActiveCommsChannel?> getActiveChannel() async {
    final json = await _api.getNullableMap(
      NetworkSettings.activeCommsChannelPath,
    );
    return json == null ? null : ActiveCommsChannel.fromJson(json);
  }

  Future<SocialVoiceRoomCredentials> joinSocialVoiceRoom({
    required double latitude,
    required double longitude,
    required String displayName,
  }) async {
    final json = await _api.post(
      NetworkSettings.socialVoiceJoinPath,
      {
        'latitude': latitude,
        'longitude': longitude,
        'displayName': displayName,
      },
    );
    return SocialVoiceRoomCredentials.fromJson(json);
  }

  Future<List<CommsMessage>> getMessages(String channelId) async {
    final json = await _api.getList(
      '${NetworkSettings.commsMessagesPath(channelId)}?limit=50',
    );
    return json.map(CommsMessage.fromJson).toList(growable: false);
  }

  Future<CommsMessage> sendMessage(String channelId, String content) async {
    final json = await _api.post(NetworkSettings.commsMessagesPath(channelId), {
      'content': content,
    });
    return CommsMessage.fromJson(json);
  }

  Future<List<RadioQueueEntry>> getRadioQueue(String channelId) async {
    final json = await _api.getList(
      NetworkSettings.commsRadioQueuePath(channelId),
    );
    return json.map(RadioQueueEntry.fromJson).toList(growable: false);
  }
}
