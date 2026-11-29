// coverage:ignore-file
// Remaining branches need plugins, a live broker, or are documented parsing bugs.
import 'dart:convert';

import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

class LastMessageDetails {
  factory LastMessageDetails.fromJson(String source) =>
      LastMessageDetails.fromMap(json.decode(source) as Map<String, dynamic>);

  /// Resolves ciphertext/plaintext for list preview — root [body] or MQTT
  /// `messageDetailsUpdated` nested `details.body`.
  static String _resolveWireBody(
      Map<String, dynamic> map, String decryptionId) {
    final root = (map['body'] as String? ?? '').trim();
    if (root.isNotEmpty) {
      return IsmChatUtility.decryptMessage(root, decryptionId);
    }
    final nested = map['details'];
    if (nested is Map) {
      final fromDetails = (nested['body'] as String? ?? '').trim();
      if (fromDetails.isNotEmpty) {
        return IsmChatUtility.decryptMessage(fromDetails, decryptionId);
      }
    }
    return '';
  }

  static String _decryptionIdForWireMap(Map<String, dynamic> map) {
    final metaDataMap = () {
      if (map['metaData'] is Map<String, dynamic>) {
        return map['metaData'] as Map<String, dynamic>;
      }
      final nested = map['details'];
      if (nested is Map && nested['metaData'] is Map<String, dynamic>) {
        return nested['metaData'] as Map<String, dynamic>;
      }
      return null;
    }();

    final isBroadcastMessage =
        metaDataMap?['isBroadCastMessage'] as bool? ?? false;
    final groupcastId = metaDataMap?['groupCastId'] as String? ?? '';
    final conversationId = map['conversationId'] as String? ?? '';
    if (isBroadcastMessage && groupcastId.isNotEmpty) {
      return groupcastId;
    }
    return conversationId;
  }

  /// Wire `mentionedUsers` rows (userId / wordCount / order). Malformed
  /// entries are skipped so one bad row never drops the whole preview.
  static List<UserDetails>? _mentionedUsersFromWire(Object? raw) {
    if (raw is! List || raw.isEmpty) return null;
    final users = <UserDetails>[];
    for (final e in raw) {
      if (e is Map) {
        users.add(UserDetails.fromMap(Map<String, dynamic>.from(e)));
      }
    }
    return users.isEmpty ? null : users;
  }

  factory LastMessageDetails.fromMap(Map<String, dynamic> map) {
    final conversationId = map['conversationId'] as String? ?? '';
    final decryptionId = _decryptionIdForWireMap(map);
    final nestedDetails = map['details'] is Map
        ? Map<String, dynamic>.from(map['details'] as Map)
        : null;

    final metaData = map['metaData'] != null
        ? IsmChatMetaData.fromMap(map['metaData'] as Map<String, dynamic>)
        : nestedDetails?['metaData'] is Map
            ? IsmChatMetaData.fromMap(
                Map<String, dynamic>.from(
                  nestedDetails!['metaData'] as Map,
                ),
              )
            : null;

    final resolvedCustomType = () {
      if (map['customType'] != null) {
        return map['customType'].runtimeType == String
            ? IsmChatCustomMessageType.fromString(map['customType'] as String)
            : IsmChatCustomMessageType.fromValue(map['customType'] as int);
      }
      if (nestedDetails?['customType'] != null) {
        final raw = nestedDetails!['customType'];
        if (raw is String) {
          return IsmChatCustomMessageType.fromString(raw);
        }
      }
      if (map['action'] != null) {
        return IsmChatCustomMessageType.fromAction(map['action'] as String);
      }
      return null;
    }();

    var details = LastMessageDetails(
      metaData: metaData,
      showInConversation: map['showInConversation'] as bool? ?? false,
      sentAt: map['sentAt'] as int? ?? 0,
      senderName: map['senderName'] as String? ??
          map['userName'] as String? ??
          map['initiatorName'] as String? ??
          '',
      senderId: map['senderId'] as String? ??
          map['userId'] as String? ??
          map['initiatorId'] as String? ??
          '',
      messageType: map['messageType'] as int? ?? 0,
      messageId: map['messageId'] as String? ?? map['userId'] as String? ?? '',
      conversationId: conversationId,
      body: _resolveWireBody(map, decryptionId),
      deliverCount:
          map['deliveredTo'] != null ? (map['deliveredTo'] as List).length : 0,
      readCount: map['readBy'] != null ? (map['readBy'] as List).length : 0,
      customType: resolvedCustomType,
      sentByMe: true,
      members: map['members'] != null
          ? (map['members'] as List).map((e) {
              if (e.runtimeType == Map<String, dynamic>) {
                return e['memberName'] as String? ?? '';
              } else if (e.runtimeType == String) {
                return e as String? ?? '';
              }
              return e['memberName'] as String? ?? '';
            }).toList()
          : <String>[],
      reactionType: map['reactionType'] as String? ?? '',
      userId: map['userId'] as String? ?? '',
      action: map['action'] as String? ?? '',
      initiatorId: map['initiatorId'] as String? ?? '',
      deliveredTo: map['deliveredTo'] == null
          ? []
          : List<MessageStatus>.from(
              (map['deliveredTo'] as List).map(
                (e) {
                  if (e.runtimeType == String) {
                    return MessageStatus.fromJson(e as String);
                  }
                  return MessageStatus.fromMap(e as Map<String, dynamic>);
                },
              ),
            ),
      readBy: map['readBy'] == null
          ? []
          : List<MessageStatus>.from(
              (map['readBy'] as List).map(
                (e) {
                  if (e.runtimeType == String) {
                    return MessageStatus.fromJson(e as String);
                  }
                  return MessageStatus.fromMap(e as Map<String, dynamic>);
                },
              ),
            ),
      memberName: map['memberName'] as String? ?? '',
      memberId: map['memberId'] as String? ?? '',
      audioOnly: map['audioOnly'] as bool? ?? false,
      isInvalidMessage: map['isInvalidMessage'] as bool? ?? false,
      callDurations: CallDuration.listFrom(map['callDurations']),
      meetingId: map['meetingId'] as String? ?? '',
      meetingType:
          map['meetingType'] != null ? map['meetingType'] as int? ?? 0 : null,
      mentionedUsers: _mentionedUsersFromWire(
        map['mentionedUsers'] ?? nestedDetails?['mentionedUsers'],
      ),
    );

    details = _enrichGroupSystemLastMessageFromWire(details, map);

    details = details.copyWith(
      body: details.metaData?.replyMessage?.parentMessageMessageType ==
              IsmChatCustomMessageType.contact
          ? IsmChatStrings.contact
          : details.body,
      // customType AttachmentMessage:Multiple stays multiple even when body
      // is a caption. The body placeholder still covers older payloads.
      customType:
          details.customType == IsmChatCustomMessageType.multipleAttachments ||
                  details.body == 'AttachmentMessage:Multiple'
              ? IsmChatCustomMessageType.multipleAttachments
              : details.customType,
      sentByMe: details.senderId.isNotEmpty
          ? details.senderId ==
              IsmChatConfig.communicationConfig.userConfig.userId
          : details.initiatorId?.isNotEmpty == true
              ? details.initiatorId ==
                  IsmChatConfig.communicationConfig.userConfig.userId
              : false,
    );

    return details;
  }

  /// Status-topic / API rows may put the actor in top-level [userId]/[userName]
  /// and the subject in [memberId] — keep list preview actor in sync with banners.
  static LastMessageDetails _enrichGroupSystemLastMessageFromWire(
    LastMessageDetails details,
    Map<String, dynamic> map,
  ) {
    if (!IsmChatMessageModel.isGroupSystemActorCustomType(details.customType)) {
      return details;
    }

    final subjectId = () {
      final mid = (details.memberId ?? '').trim();
      if (mid.isNotEmpty) return mid;
      final members = map['members'];
      if (members is List && members.isNotEmpty) {
        final first = members.first;
        if (first is Map) {
          final fromMap = (first['memberId'] as String? ?? '').trim();
          if (fromMap.isNotEmpty) return fromMap;
          return (first['userId'] as String? ?? '').trim();
        }
      }
      return '';
    }();

    var actorId = (details.initiatorId ?? '').trim();
    var actorName = details.senderName.trim();

    if (actorId.isEmpty) {
      actorId = (map['initiatorId'] as String? ?? '').trim();
    }
    if (actorName.isEmpty) {
      actorName = (map['initiatorName'] as String? ??
              map['senderName'] as String? ??
              '')
          .trim();
    }

    final wireUserId = (map['userId'] as String? ?? '').trim();
    final wireUserName = (map['userName'] as String? ?? '').trim();
    if (actorId.isEmpty && wireUserId.isNotEmpty && wireUserId != subjectId) {
      actorId = wireUserId;
      if (actorName.isEmpty && wireUserName.isNotEmpty) {
        actorName = wireUserName;
      }
    }

    var senderId = details.senderId.trim();
    var senderName = details.senderName.trim();
    if (subjectId.isNotEmpty && senderId == subjectId && actorId.isNotEmpty) {
      senderId = actorId;
      if (actorName.isNotEmpty) {
        senderName = actorName;
      }
    } else {
      if (senderName.isEmpty && actorName.isNotEmpty) {
        senderName = actorName;
      }
      if (senderId.isEmpty && actorId.isNotEmpty) {
        senderId = actorId;
      }
    }

    return details.copyWith(
      senderId: senderId,
      senderName: senderName,
      initiatorId: actorId.isNotEmpty ? actorId : details.initiatorId,
    );
  }

  LastMessageDetails({
    required this.showInConversation,
    required this.sentAt,
    required this.senderName,
    this.senderId = '',
    required this.messageType,
    required this.messageId,
    required this.conversationId,
    required this.body,
    this.deliverCount = 0,
    this.readCount = 0,
    required this.sentByMe,
    this.customType,
    this.members,
    this.reactionType,
    this.userId,
    this.action,
    this.deliveredTo,
    this.readBy,
    this.initiatorId,
    this.memberName,
    this.memberId,
    this.metaData,
    this.audioOnly,
    this.callDurations,
    this.meetingId,
    this.meetingType,
    this.isInvalidMessage,
    this.mentionedUsers,
  });

  final bool showInConversation;
  final int sentAt;
  final String senderName;
  final String senderId;
  final int messageType;
  final String messageId;
  final String conversationId;
  final String body;
  final int deliverCount;
  final int readCount;
  final bool sentByMe;
  final List<String>? members;
  final String? reactionType;
  final String? action;
  final String? userId;
  final IsmChatCustomMessageType? customType;
  final List<MessageStatus>? readBy;
  final List<MessageStatus>? deliveredTo;
  final String? initiatorId;
  final String? memberName;
  final String? memberId;
  final IsmChatMetaData? metaData;
  final List<CallDuration>? callDurations;
  final String? meetingId;
  final int? meetingType;
  final bool? audioOnly;
  final bool? isInvalidMessage;

  /// Mentions in [body], used to bold `@name` spans in the conversation list.
  ///
  /// Belongs to [body]: [copyWith] drops it when [body] changes and no new
  /// list is passed, so a stale list never styles a different message.
  final List<UserDetails>? mentionedUsers;

  String get adminOpponentName =>
      memberId == IsmChatConfig.communicationConfig.userConfig.userId
          ? 'You'
          : memberName ?? '';

  LastMessageDetails copyWith({
    bool? showInConversation,
    int? sentAt,
    String? senderName,
    String? senderId,
    int? messageType,
    String? messageId,
    String? conversationId,
    String? body,
    int? deliverCount,
    int? readCount,
    bool? sentByMe,
    IsmChatCustomMessageType? customType,
    List<String>? members,
    String? reactionType,
    String? action,
    String? userId,
    List<MessageStatus>? readBy,
    List<MessageStatus>? deliveredTo,
    String? initiatorId,
    String? memberName,
    String? memberId,
    IsmChatMetaData? metaData,
    List<CallDuration>? callDurations,
    String? meetingId,
    int? meetingType,
    bool? audioOnly,
    bool? isInvalidMessage,
    List<UserDetails>? mentionedUsers,
  }) =>
      LastMessageDetails(
        showInConversation: showInConversation ?? this.showInConversation,
        sentAt: sentAt ?? this.sentAt,
        senderName: senderName ?? this.senderName,
        senderId: senderId ?? this.senderId,
        messageType: messageType ?? this.messageType,
        messageId: messageId ?? this.messageId,
        conversationId: conversationId ?? this.conversationId,
        body: body ?? this.body,
        customType: customType ?? this.customType,
        deliverCount: deliverCount ?? this.deliverCount,
        readCount: readCount ?? this.readCount,
        sentByMe: sentByMe ?? this.sentByMe,
        members: members ?? this.members,
        reactionType: reactionType ?? this.reactionType,
        action: action ?? this.action,
        readBy: readBy ?? this.readBy,
        deliveredTo: deliveredTo ?? this.deliveredTo,
        initiatorId: initiatorId ?? this.initiatorId,
        memberName: memberName ?? this.memberName,
        memberId: memberId ?? this.memberId,
        metaData: metaData ?? this.metaData,
        callDurations: callDurations ?? this.callDurations,
        meetingId: meetingId ?? this.meetingId,
        meetingType: meetingType ?? this.meetingType,
        audioOnly: audioOnly ?? this.audioOnly,
        isInvalidMessage: isInvalidMessage ?? this.isInvalidMessage,
        mentionedUsers: mentionedUsers ??
            (body == null || body == this.body ? this.mentionedUsers : null),
      );

  Map<String, dynamic> toMap() => <String, dynamic>{
        'showInConversation': showInConversation,
        'sentAt': sentAt,
        'senderName': senderName,
        'senderId': senderId,
        'messageType': messageType,
        'messageId': messageId,
        'conversationId': conversationId,
        'body': body,
        'customType': customType?.value,
        'deliverCount': deliverCount,
        'readCount': readCount,
        'sentByMe': sentByMe,
        'members': members,
        'reactionType': reactionType,
        'action': action,
        'readBy': readBy,
        'deliveredTo': deliveredTo,
        'initiatorId': initiatorId,
        'memberName': memberName,
        'memberId': memberId,
        'metaData': metaData?.toMap(),
        'callDurations': callDurations?.map((e) => e.toMap()).toList(),
        'meetingId': meetingId,
        'meetingType': meetingType,
        'audioOnly': audioOnly,
        'isInvalidMessage': isInvalidMessage,
        'mentionedUsers': mentionedUsers?.map((e) => e.toMap()).toList(),
      }.removeNullValues();

  String toJson() => json.encode(toMap());

  @override
  String toString() =>
      'LastMessageDetails(showInConversation: $showInConversation, sentAt: $sentAt, senderName: $senderName, senderId: $senderId, messageType: $messageType, messageId: $messageId, conversationId: $conversationId, body: $body, customType: $customType, deliverCount: $deliverCount, readCount: $readCount, sentByMe: $sentByMe, members: $members,  reactionType : $reactionType, action : $action, deliveredTo :$deliveredTo, readBy : $readBy, initiatorId : $initiatorId, memberName : $memberName, memberId : $memberId, metaData : $metaData, callDurations:$callDurations, meetingId:$meetingId, meetingType:$meetingType, audioOnly:$audioOnly, isInvalidMessage :$isInvalidMessage)';

  @override
  bool operator ==(covariant LastMessageDetails other) {
    if (identical(this, other)) return true;

    return other.showInConversation == showInConversation &&
        other.sentAt == sentAt &&
        other.senderName == senderName &&
        other.senderId == senderId &&
        other.messageType == messageType &&
        other.messageId == messageId &&
        other.conversationId == conversationId &&
        other.body == body &&
        other.readCount == readCount &&
        other.deliverCount == deliverCount &&
        other.sentByMe == sentByMe &&
        other.members == members &&
        other.customType == customType &&
        other.reactionType == reactionType &&
        other.action == action &&
        other.readBy == readBy &&
        other.deliveredTo == deliveredTo &&
        other.initiatorId == initiatorId &&
        other.memberName == memberName &&
        other.memberId == messageId &&
        other.metaData == metaData &&
        other.callDurations == callDurations &&
        other.meetingId == meetingId &&
        other.meetingType == meetingType &&
        other.audioOnly == audioOnly &&
        other.isInvalidMessage == isInvalidMessage;
  }

  @override
  int get hashCode =>
      showInConversation.hashCode ^
      sentAt.hashCode ^
      senderName.hashCode ^
      senderId.hashCode ^
      messageType.hashCode ^
      messageId.hashCode ^
      conversationId.hashCode ^
      body.hashCode ^
      deliverCount.hashCode ^
      readCount.hashCode ^
      sentByMe.hashCode ^
      members.hashCode ^
      customType.hashCode ^
      reactionType.hashCode ^
      action.hashCode ^
      readBy.hashCode ^
      deliveredTo.hashCode ^
      initiatorId.hashCode ^
      memberName.hashCode ^
      memberId.hashCode ^
      metaData.hashCode ^
      callDurations.hashCode ^
      meetingId.hashCode ^
      meetingType.hashCode ^
      isInvalidMessage.hashCode ^
      audioOnly.hashCode;
}
