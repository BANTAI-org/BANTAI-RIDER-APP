import '../../core/constants/network_settings.dart';
import '../../core/network/api_client.dart';
import '../../domain/entities/comms_data.dart';

class CommsRemoteDataSource {
  const CommsRemoteDataSource(this._api);

  final ApiClient _api;

  Future<String> getRiderDisplayName() async {
    final profile = await _api.get(NetworkSettings.profilePath);
    final parts = [profile['f_name'], profile['m_name'], profile['l_name']]
        .whereType<String>()
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .toList(growable: false);
    return parts.isEmpty ? 'Rider' : parts.join(' ');
  }

  Future<String?> getRiderId() async {
    final profile = await _api.get(NetworkSettings.profilePath);
    return profile['id'] is String ? profile['id'] as String : null;
  }

  Future<ActiveCommsChannel?> getActiveChannel() async {
    final json = await _api.getNullableMap(
      NetworkSettings.activeCommsChannelPath,
    );
    return json == null ? null : ActiveCommsChannel.fromJson(json);
  }

  Future<IncidentVoiceCredentials> joinIncidentVoice({
    required String incidentId,
    required String displayName,
  }) async {
    final json = await _api.post(
      NetworkSettings.incidentCommsJoinPath(incidentId),
      {'displayName': displayName},
    );
    return IncidentVoiceCredentials.fromJson(json);
  }

  Future<IncidentMicRequest> requestIncidentMicrophone({
    required String channelId,
    String mode = 'PTT',
  }) async {
    final response = await _api.post(
      NetworkSettings.commsRadioRequestPath(channelId),
      {'mode': mode},
    );
    return IncidentMicRequest.fromJson(response);
  }

  Future<void> releaseIncidentMicrophone({
    required String channelId,
    required String queueId,
  }) async {
    await _api.post(NetworkSettings.commsRadioReleasePath(channelId), {
      'queueId': queueId,
    });
  }

  Future<void> recordPeerResponse({
    required String incidentId,
    required String status,
  }) async {
    await _api.post(
      NetworkSettings.incidentPeerResponsePath(incidentId),
      {'status': status},
    );
 }

  Future<List<RadioQueueEntry>> getIncidentRadioQueue(String channelId) async {
    final json = await _api.getList(
      NetworkSettings.commsRadioQueuePath(channelId),
    );
    return json.map(RadioQueueEntry.fromJson).toList(growable: false);
  }

  Future<SocialVoiceRoomCredentials> joinSocialVoiceRoom({
    required double latitude,
    required double longitude,
    required String displayName,
  }) async {
    final json = await _api.post(NetworkSettings.socialVoiceJoinPath, {
      'latitude': latitude,
      'longitude': longitude,
      'displayName': displayName,
    });
    return SocialVoiceRoomCredentials.fromJson(json);
  }

  Future<SocialChatChannel> getSocialChatLounge() async {
    final json = await _api.get(NetworkSettings.socialChatLoungePath);
    return SocialChatChannel.fromJson(json);
  }

  Future<void> joinSocialChatLounge(String channelId) async {
    await _api.post(NetworkSettings.socialChatJoinPath(channelId), {});
  }



  Future<List<SocialChatMessage>> getSocialChatMessages(
    String channelId,
  ) async {
    final json = await _api.getList(
      '${NetworkSettings.socialChatMessagesPath(channelId)}?limit=50',
    );
    return json.map(SocialChatMessage.fromJson).toList(growable: false);
  }

  Future<SocialChatMessage> sendSocialChatMessage(
    String channelId,
    String content,
  ) async {
    final json = await _api.post(
      NetworkSettings.socialChatMessagesPath(channelId),
      {'content': content},
    );
    return SocialChatMessage.fromJson(json);
  }

  Future<List<CommsMessage>> getMessages(String channelId) async {
    final json = await _api.getList(
      '${NetworkSettings.commsMessagesPath(channelId)}?limit=50',
    );
    return json.map(CommsMessage.fromJson).toList(growable: false);
  }

  Future<List<ParticipantProfile>> getParticipants(String channelId) async {
    final json = await _api.getList(
      NetworkSettings.commsParticipantsPath(channelId),
    );
    return json.map(ParticipantProfile.fromJson).toList(growable: false);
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
