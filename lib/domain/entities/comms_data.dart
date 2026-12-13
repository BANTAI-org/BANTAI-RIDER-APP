class ActiveCommsChannel {
  const ActiveCommsChannel({
    required this.channelId,
    required this.incidentId,
    required this.channelName,
    required this.incidentStatus,
  });

  final String channelId;
  final String incidentId;
  final String channelName;
  final String incidentStatus;

  factory ActiveCommsChannel.fromJson(Map<String, dynamic> json) {
    final channelId = json['channel_id'];
    final incidentId = json['incident_id'];
    final channelName = json['channel_name'];
    final incidentStatus = json['incident_status'];
    if (channelId is! String ||
        incidentId is! String ||
        channelName is! String ||
        incidentStatus is! String) {
      throw const FormatException('Invalid active comms channel payload.');
    }
    return ActiveCommsChannel(
      channelId: channelId,
      incidentId: incidentId,
      channelName: channelName,
      incidentStatus: incidentStatus,
    );
  }
}

class SocialVoiceRoomCredentials {
  const SocialVoiceRoomCredentials({
    required this.geohash,
    required this.meetingId,
    required this.authToken,
  });

  final String geohash;
  final String meetingId;
  final String authToken;

  factory SocialVoiceRoomCredentials.fromJson(Map<String, dynamic> json) {
    final geohash = json['geohash'];
    final meetingId = json['meetingId'];
    final authToken = json['authToken'];
    if (geohash is! String ||
        geohash.isEmpty ||
        meetingId is! String ||
        meetingId.isEmpty ||
        authToken is! String ||
        authToken.isEmpty) {
      throw const FormatException('Invalid social voice room payload.');
    }
    return SocialVoiceRoomCredentials(
      geohash: geohash,
      meetingId: meetingId,
      authToken: authToken,
    );
  }
}

class IncidentVoiceCredentials {
  const IncidentVoiceCredentials({
    required this.channelId,
    required this.authToken,
  });

  final String channelId;
  final String authToken;

  factory IncidentVoiceCredentials.fromJson(Map<String, dynamic> json) {
    final channelId = json['channelId'];
    final authToken = json['authToken'];
    if (channelId is! String ||
        channelId.isEmpty ||
        authToken is! String ||
        authToken.isEmpty) {
      throw const FormatException('Invalid incident voice credentials.');
    }
    return IncidentVoiceCredentials(channelId: channelId, authToken: authToken);
  }
}

class IncidentMicRequest {
  const IncidentMicRequest({required this.status, this.queueId});

  final String status;
  final String? queueId;

  bool get isGranted => status.toLowerCase() == 'granted';

  factory IncidentMicRequest.fromJson(Map<String, dynamic> json) {
    final status = json['status'];
    final queueId = json['queueId'] ?? json['queue_id'];
    if (status is! String || (queueId != null && queueId is! String)) {
      throw const FormatException('Invalid microphone request response.');
    }
    return IncidentMicRequest(status: status, queueId: queueId as String?);
  }
}

class CommsMessage {
  const CommsMessage({
    required this.id,
    required this.channelId,
    required this.senderId,
    required this.type,
    required this.content,
    required this.createdAt,
  });

  final String id;
  final String channelId;
  final String? senderId;
  final String type;
  final String content;
  final DateTime createdAt;

  factory CommsMessage.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final channelId = json['channel_id'];
    final senderId = json['sender_id'];
    final type = json['type'];
    final content = json['content'];
    final createdAt = json['created_at'];
    if (id is! String ||
        channelId is! String ||
        (senderId != null && senderId is! String) ||
        type is! String ||
        content is! String ||
        createdAt is! String) {
      throw const FormatException('Invalid comms message payload.');
    }
    final parsedCreatedAt = DateTime.tryParse(createdAt);
    if (parsedCreatedAt == null) {
      throw const FormatException('Invalid comms message timestamp.');
    }
    return CommsMessage(
      id: id,
      channelId: channelId,
      senderId: senderId is String ? senderId : null,
      type: type,
      content: content,
      createdAt: parsedCreatedAt,
    );
  }
}

class SocialChatChannel {
  const SocialChatChannel({
    required this.id,
    required this.name,
    this.operatorName,
    this.isJoined = false,
  });

  final String id;
  final String name;
  final String? operatorName;
  final bool isJoined;

  factory SocialChatChannel.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final name = json['name'];
    if (id is! String || name is! String) {
      throw const FormatException('Invalid social chat channel payload.');
    }
    return SocialChatChannel(
      id: id,
      name: name,
      operatorName: json['operator_name'] as String?,
      isJoined: json['is_joined'] == true,
    );
  }
}

class SocialChatMessage {
  const SocialChatMessage({
    required this.id,
    required this.channelId,
    required this.senderId,
    required this.senderName,
    required this.content,
    required this.createdAt,
    this.senderAvatarUrl,
  });

  final String id;
  final String channelId;
  final String senderId;
  final String senderName;
  final String content;
  final DateTime createdAt;
  final String? senderAvatarUrl;

  factory SocialChatMessage.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final channelId = json['channel_id'];
    final senderId = json['sender_id'];
    final senderName = json['sender_name'];
    final content = json['content'];
    final createdAt = json['created_at'];
    final parsedDate = createdAt is String
        ? DateTime.tryParse(createdAt)
        : null;
    if (id is! String ||
        channelId is! String ||
        senderId is! String ||
        senderName is! String ||
        content is! String ||
        parsedDate == null) {
      throw const FormatException('Invalid social chat message payload.');
    }
    return SocialChatMessage(
      id: id,
      channelId: channelId,
      senderId: senderId,
      senderName: senderName,
      content: content,
      createdAt: parsedDate,
      senderAvatarUrl: json['sender_avatar_url'] as String?,
    );
  }
}

class RadioQueueEntry {
  const RadioQueueEntry({
    required this.queueId,
    required this.userId,
    required this.userName,
    required this.status,
    required this.requestedAt,
  });

  final String queueId;
  final String userId;
  final String userName;
  final String status;
  final DateTime? requestedAt;

  factory RadioQueueEntry.fromJson(Map<String, dynamic> json) {
    final queueId = json['queue_id'];
    final userId = json['user_id'];
    final userName = json['user_name'];
    final status = json['status'];
    final requestedAt = json['requested_at'];
    if (queueId is! String ||
        userId is! String ||
        userName is! String ||
        status is! String ||
        (requestedAt != null && requestedAt is! String)) {
      throw const FormatException('Invalid comms radio queue payload.');
    }
    final parsedRequestedAt = requestedAt is String
        ? DateTime.tryParse(requestedAt)
        : null;
    if (requestedAt is String && parsedRequestedAt == null) {
      throw const FormatException('Invalid radio queue timestamp.');
    }
    return RadioQueueEntry(
      queueId: queueId,
      userId: userId,
      userName: userName,
      status: status,
      requestedAt: parsedRequestedAt,
    );
  }
}
