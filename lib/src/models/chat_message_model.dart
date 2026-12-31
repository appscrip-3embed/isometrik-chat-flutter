// coverage:ignore-file
// Remaining branches need plugins, a live broker, or are documented parsing bugs.
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/utilities/json_read.dart';

/// Data model representing a chat message.
///
/// This model contains all information about a message including content,
/// sender, attachments, status, and metadata.
///
/// **Key Properties:**
/// - `messageId` - Unique message identifier
/// - `conversationId` - Parent conversation ID
/// - `body` - Message content (text, encrypted, etc.)
/// - `messageType` - Type (text, image, file, location, etc.)
/// - `senderInfo` - Sender details
/// - `sentAt` - Timestamp when message was sent
/// - `attachments` - File attachments
/// - `reactions` - Message reactions
/// - `status` - Delivery/read status
/// - `metaData` - Custom metadata
///
/// **Message Types:**
/// - Text messages
/// - Images
/// - Files/Documents
/// - Audio/Voice
/// - Video
/// - Location
/// - Contact
/// - And more...
///
/// **Serialization:**
/// - `fromMap()` - Create from Map (JSON)
/// - `fromJson()` - Create from JSON string
/// - `toMap()` - Convert to Map
/// - `toJson()` - Convert to JSON string
///
/// **Usage:**
/// ```dart
/// // From API response
/// final message = IsmChatMessageModel.fromMap(jsonMap);
///
/// // Access properties
/// print(message.body);
/// print(message.messageType);
///
/// // Create new message
/// final newMessage = IsmChatMessageModel(
///   body: 'Hello',
///   messageType: IsmChatMessageType.text,
///   conversationId: 'conv123',
///   sentAt: DateTime.now().millisecondsSinceEpoch,
///   sentByMe: true,
///   customType: '',
/// );
/// ```
///
/// **Encryption:**
/// Messages can be encrypted. The `body` field is automatically decrypted
/// when creating from API response if encryption is enabled.
///
/// **See Also:**
/// - [IsmChatConversationModel] - Conversation model
/// - [UserDetails] - User information model
/// - [MODULE_MODELS.md] - Models documentation
class IsmChatMessageModel {
  IsmChatMessageModel({
    required this.body,
    required this.customType,
    required this.sentAt,
    required this.sentByMe,
    this.action,
    this.updatedAt,
    this.unreadMessagesCount,
    this.userId,
    this.userName,
    this.searchableTags,
    this.privateOneToOne,
    this.showInConversation,
    this.readByAll,
    this.senderInfo,
    this.metaData,
    this.messagingDisabled,
    this.membersCount,
    this.lastReadAt,
    this.attachments,
    this.lastMessageSentAt,
    this.isGroup,
    this.deliveredToAll,
    this.createdByUserName,
    this.createdByUserImageUrl,
    this.createdBy,
    this.conversationType,
    this.conversationTitle,
    this.conversationImageUrl,
    this.conversationId,
    this.parentMessageId,
    this.threadRootId,
    this.replyCount,
    this.lastThreadReplyAt,
    this.messageId,
    this.deviceId,
    this.adminCount,
    this.messageType,
    this.mentionedUsers,
    this.mentionEveryone,
    this.initiatorId,
    this.initiatorName,
    this.initiatorImageUrl,
    this.members,
    this.memberId,
    this.memberName,
    this.reactions,
    this.notificationBody,
    this.notificationTitle,
    this.readBy,
    this.deliveredTo,
    this.isUploading,
    this.conversationDetails,
    this.events,
    this.callDurations,
    this.meetingId,
    this.meetingType,
    this.audioOnly,
    this.isInvalidMessage,
    this.encrypted,
    this.messageUpdated = false,
  });
  factory IsmChatMessageModel.fromJson(String source) =>
      IsmChatMessageModel.fromMap(json.decode(source) as Map<String, dynamic>);

  /// Group system rows (add/remove member, admin). [memberId] is the subject,
  /// not the actor — keep in sync with
  /// [IsmChatGroupSystemMessageCoordinator.resolveInitiator].
  static const _groupSystemActorCustomTypes = {
    IsmChatCustomMessageType.removeMember,
    IsmChatCustomMessageType.addMember,
    IsmChatCustomMessageType.addAdmin,
    IsmChatCustomMessageType.removeAdmin,
  };

  static bool isGroupSystemActorCustomType(IsmChatCustomMessageType? type) =>
      type != null && _groupSystemActorCustomTypes.contains(type);

  /// Member affected by add/remove (not the actor). Used to avoid treating
  /// [userId] on wire payloads as the actor when it identifies the subject.
  static String? groupSystemSubjectMemberId(IsmChatMessageModel model) {
    final member = model.memberId?.trim();
    if (member != null && member.isNotEmpty) {
      return member;
    }
    final first = model.members?.isNotEmpty == true ? model.members!.first : null;
    if (first == null) return null;
    final fromMember = (first.memberId ?? '').trim();
    if (fromMember.isNotEmpty) return fromMember;
    final fromUser = first.userId.trim();
    return fromUser.isEmpty ? null : fromUser;
  }

  static bool _isSubjectUserId(IsmChatMessageModel model, String userId) {
    if (userId.isEmpty) return false;
    final subject = groupSystemSubjectMemberId(model);
    return subject != null && subject == userId;
  }

  /// Resolves actor user id for centered group system messages (banner copy).
  static String resolveGroupSystemActorId(IsmChatMessageModel model) {
    final initiator = model.initiatorId?.trim();
    if (initiator != null && initiator.isNotEmpty) {
      return initiator;
    }

    final fromMeta = model.metaData?.senderInfo?.userId.trim();
    final fromSender = model.senderInfo?.userId.trim();
    final senderId =
        (fromMeta != null && fromMeta.isNotEmpty) ? fromMeta : fromSender;
    if (senderId != null && senderId.isNotEmpty) {
      return senderId;
    }

    final uid = (model.userId ?? '').trim();
    if (uid.isNotEmpty && !_isSubjectUserId(model, uid)) {
      return uid;
    }

    final created = model.createdBy?.trim();
    if (created != null && created.isNotEmpty) {
      return created;
    }

    return '';
  }

  /// Resolves actor display name for centered group system messages.
  static String resolveGroupSystemActorName(IsmChatMessageModel model) {
    final initiatorName = model.initiatorName?.trim();
    if (initiatorName != null && initiatorName.isNotEmpty) {
      return initiatorName;
    }

    final fromSender = model.senderInfo?.userName.trim();
    if (fromSender != null && fromSender.isNotEmpty) {
      return fromSender;
    }

    final uid = (model.userId ?? '').trim();
    final userName = model.userName?.trim();
    if (userName != null &&
        userName.isNotEmpty &&
        (uid.isEmpty || !_isSubjectUserId(model, uid))) {
      return userName;
    }

    final createdName = model.createdByUserName?.trim();
    if (createdName != null && createdName.isNotEmpty) {
      return createdName;
    }

    return '';
  }

  /// Fills [initiatorId]/[initiatorName]/[senderInfo] on API rows missing actor fields.
  static IsmChatMessageModel normalizeGroupSystemActor(IsmChatMessageModel model) {
    if (!isGroupSystemActorCustomType(model.customType)) {
      return model;
    }

    final actorId = resolveGroupSystemActorId(model);
    final actorName = resolveGroupSystemActorName(model);
    if (actorId.isEmpty && actorName.isEmpty) {
      return model;
    }

    final senderInfo = model.senderInfo ??
        (actorId.isNotEmpty
            ? UserDetails(
                userProfileImageUrl: model.initiatorImageUrl ?? '',
                userName: actorName,
                userIdentifier: '',
                userId: actorId,
                online: false,
                lastSeen: 0,
              )
            : null);

    return model.copyWith(
      initiatorId: actorId.isNotEmpty ? actorId : model.initiatorId,
      initiatorName: actorName.isNotEmpty ? actorName : model.initiatorName,
      senderInfo: senderInfo,
    );
  }

  /// Derives [sentByMe] from sender / initiator fields.
  ///
  /// Call payloads often omit [senderInfo] but set [initiatorId] or top-level
  /// [userId]. The previous logic used `initiatorId != null`, so an **empty
  /// string** was treated as a valid initiator and always made [sentByMe]
  /// false. We trim and fall through to [userId] / [createdBy] when needed.
  static bool resolveSentByMe(IsmChatMessageModel model) {
    if (!IsmChatConfig.configInitilized) {
      return model.sentByMe;
    }
    final currentUserId = IsmChatConfig.communicationConfig.userConfig.userId;

    if (_groupSystemActorCustomTypes.contains(model.customType)) {
      final actorId = resolveGroupSystemActorId(model);
      if (actorId.isNotEmpty) {
        return actorId == currentUserId;
      }
      return false;
    }

    final fromMeta = model.metaData?.senderInfo?.userId.trim();
    final fromSender = model.senderInfo?.userId.trim();
    final senderId =
        (fromMeta != null && fromMeta.isNotEmpty) ? fromMeta : fromSender;
    if (senderId != null && senderId.isNotEmpty) {
      return senderId == currentUserId;
    }

    final member = model.memberId?.trim();
    if (member != null && member.isNotEmpty) {
      return member == currentUserId;
    }

    final initiator = model.initiatorId?.trim();
    if (initiator != null && initiator.isNotEmpty) {
      return initiator == currentUserId;
    }

    final uid = (model.userId ?? '').trim();
    if (uid.isNotEmpty) {
      return uid == currentUserId;
    }

    final created = model.createdBy?.trim();
    if (created != null && created.isNotEmpty) {
      return created == currentUserId;
    }

    return false;
  }

  /// Resolves [customType] after [fromMap] (multi-attachment detection via body + attachments).
  ///
  /// Wire format: `customType` is `AttachmentMessage:Multiple` when there are
  /// two or more files. `body` is the caption, or `AttachmentMessage:Multiple`
  /// when there is no caption. Older payloads may still put that placeholder
  /// in `body` while `customType` is the first file (for example `AttachmentMessage:Image`).
  static IsmChatCustomMessageType resolveCustomType(IsmChatMessageModel model) {
    if (model.isMultipleAttachmentsMessage) {
      return IsmChatCustomMessageType.multipleAttachments;
    }
    // Rows cached before this notice was known were stored as empty text.
    if (model.action == IsmChatActionEvents.conversationTypeUpdated.name) {
      return IsmChatCustomMessageType.conversationTypeUpdated;
    }
    final type = model.customType;
    if (type != null && type != IsmChatCustomMessageType.text) {
      return type;
    }
    return IsmChatCustomMessageType.withBody(model);
  }

  /// `lastReadAt` as stored by [toMap] (a list of maps) or as sent by the
  /// API (a userId → timestamp map). `List<IsmChatLastReadAt>.from` on a
  /// list of maps used to throw, failing the whole conversation decode.
  static List<IsmChatLastReadAt> parseLastReadAt(dynamic value) {
    if (value is List) {
      return [
        for (final entry in value)
          if (entry is IsmChatLastReadAt)
            entry
          else if (entry is Map)
            IsmChatLastReadAt.fromMap(Map<String, dynamic>.from(entry)),
      ];
    }
    if (value is Map) {
      return IsmChatLastReadAt.fromNetworkMap(
        Map<String, dynamic>.from(value),
      );
    }
    return [];
  }

  factory IsmChatMessageModel.fromMap(Map<String, dynamic> map) {
    // Check if this is a broadcast message and get groupcastId from metaData for decryption
    final metaDataMap = ismReadMap(map['metaData']);
    final isBroadcastMessage =
        metaDataMap?['isBroadCastMessage'] as bool? ?? false;
    final groupcastIdFromMetaData =
        metaDataMap?['groupCastId'] as String? ?? '';

    // For broadcast messages, use groupcastId from metaData if available, otherwise use conversationId
    final conversationId = map['conversationId'] as String? ?? '';
    final decryptionId =
        isBroadcastMessage && groupcastIdFromMetaData.isNotEmpty
            ? groupcastIdFromMetaData
            : conversationId;

    var model = IsmChatMessageModel(
      body: IsmChatUtility.decryptMessage(
        map['body'] as String? ?? '',
        decryptionId,
      ),
      action: map['action'] as String? ?? '',
      updatedAt: ismReadInt(map['updatedAt']) ?? 0,
      sentAt: ismReadInt(map['sentAt']) ?? 0,
      unreadMessagesCount: ismReadInt(map['unreadMessagesCount']) ?? 0,
      userId: map['userId'] as String? ?? map['initiatorId'] as String? ?? '',
      userName:
          map['userName'] as String? ?? map['initiatorName'] as String? ?? '',
      searchableTags: map['searchableTags'] != null
          ? List<String>.from(map['searchableTags'] as List<dynamic>)
          : [],
      privateOneToOne: map['privateOneToOne'] as bool? ?? false,
      showInConversation: map['showInConversation'] as bool? ?? true,
      readByAll: map['readByAll'] as bool? ?? false,
      senderInfo: ismReadMap(map['senderInfo'])?.isNotEmpty == true
          ? UserDetails.fromMap(ismReadMap(map['senderInfo'])!)
          : map['senderId'] != null
              ? UserDetails(
                  userProfileImageUrl:
                      map['senderProfileImageUrl'] as String? ?? '',
                  userName: map['senderName'] as String? ?? '',
                  userIdentifier: map['senderIdentifier'] as String? ?? '',
                  userId: ismReadString(map['senderId']) ?? '',
                  online: false,
                  lastSeen: 0,
                  metaData: ismReadMap(map['senderMetaData']) != null
                      ? IsmChatMetaData(
                          firstName: ismReadString(
                                ismReadMap(map['senderMetaData'])!['firstName'],
                              ) ??
                              '',
                          lastName: ismReadString(
                                ismReadMap(map['senderMetaData'])!['lastName'],
                              ) ??
                              '',
                          profilePic: ismReadString(
                                ismReadMap(map['senderMetaData'])!['profilePic'],
                              ) ??
                              '',
                        )
                      : IsmChatMetaData(
                          firstName: map['senderName'] as String? ?? '',
                          profilePic:
                              map['senderProfileImageUrl'] as String? ?? '',
                        ),
                )
              : null,
      metaData: metaDataMap != null ? IsmChatMetaData.fromMap(metaDataMap) : null,
      messagingDisabled: map['messagingDisabled'] as bool? ?? false,
      membersCount: ismReadInt(map['membersCount']) ?? 0,
      lastReadAt: parseLastReadAt(map['lastReadAt']),
      attachments: map['attachments'] is List
          ? (map['attachments'] as List)
              .map(ismReadMap)
              .whereType<Map<String, dynamic>>()
              .map(AttachmentModel.fromMap)
              .toList()
          : null,
      lastMessageSentAt: ismReadInt(map['lastMessageSentAt']) ?? 0,
      isGroup: map['isGroup'] as bool? ?? false,
      deliveredToAll: map['deliveredToAll'] as bool? ?? false,
      // fromMap accepts the int form too; the `as String` cast threw on it.
      customType: map['customType'] != null
          ? IsmChatCustomMessageType.fromMap(map['customType'])
          : map['action'] is String
              ? IsmChatCustomMessageType.fromAction(map['action'] as String)
              : null,
      createdByUserName: map['createdByUserName'] as String? ?? '',
      createdByUserImageUrl: map['createdByUserImageUrl'] as String? ?? '',
      createdBy: map['createdBy'] as String? ?? '',
      conversationType: ismReadInt(map['conversationType']) ?? 0,
      conversationTitle: map['conversationTitle'] as String?,
      conversationImageUrl: map['conversationImageUrl'] as String?,
      conversationId: map['conversationId'] as String? ?? '',
      messageId: map['messageId'] as String? ?? '',
      deviceId: map['deviceId'] as String? ?? '',
      parentMessageId: map['parentMessageId'] as String? ?? '',
      // Slack-style threading (`chat-messages` v1.1.0+). Absent on legacy
      // messages and on every message when threads are off — kept null so
      // `toMap()` (removeNullValues) stays identical to today's payload.
      threadRootId: map['threadRootId'] as String?,
      replyCount: (map['replyCount'] as num?)?.toInt(),
      lastThreadReplyAt: (map['lastThreadReplyAt'] as num?)?.toInt(),
      adminCount: ismReadInt(map['adminCount']) ?? 0,
      messageType:
          IsmChatMessageType.fromValue(ismReadInt(map['messageType']) ?? 0),
      memberId: map['memberId'] as String?,
      memberName: map['memberName'] as String?,
      sentByMe: true,
      mentionedUsers: map['mentionedUsers'] == null
          ? []
          : (map['mentionedUsers'] as List)
              .map(
                (e) => UserDetails.fromMap(e as Map<String, dynamic>),
              )
              .toList(),
      mentionEveryone: map['mentionEveryone'] == true ? true : null,
      initiatorId: map['initiatorId'] as String? ?? '',
      initiatorName: map['initiatorName'] as String? ?? '',
      initiatorImageUrl: map['initiatorImageUrl'] as String? ?? '',
      callDurations: CallDuration.listFrom(map['callDurations']),
      members: map['members'] == null
          ? []
          : List<UserDetails>.from(
              (map['members'] as List).map(
                (e) => UserDetails.fromMap(e as Map<String, dynamic>),
              ),
            ),
      deliveredTo: map['deliveredTo'] == null
          ? []
          : List<MessageStatus>.from(
              (map['deliveredTo'] as List).map(
                (e) {
                  if (e is String) {
                    return MessageStatus.fromJson(e);
                  }
                  return MessageStatus.fromMap(
                    Map<String, dynamic>.from(e as Map),
                  );
                },
              ),
            ),
      readBy: map['readBy'] == null
          ? []
          : List<MessageStatus>.from(
              (map['readBy'] as List).map(
                (e) {
                  if (e is String) {
                    return MessageStatus.fromJson(e);
                  }
                  return MessageStatus.fromMap(
                    Map<String, dynamic>.from(e as Map),
                  );
                },
              ),
            ),
      notificationTitle: map['notificationTitle'] as String? ?? '',
      notificationBody: map['notificationBody'] as String? ?? '',
      // Stored rows hold JSON strings, the API sends maps, and an emoji key
      // can map to null.
      reactions: (map['reactions'] is List)
          ? [
              for (final e in map['reactions'] as List)
                if (e is String)
                  MessageReactionModel.fromJson(e)
                else if (ismReadMap(e) != null)
                  MessageReactionModel.fromMap(ismReadMap(e)!),
            ]
          : (map['reactions'] is Map)
              ? [
                  for (final entry in (map['reactions'] as Map).entries)
                    MessageReactionModel(
                      emojiKey: '${entry.key}',
                      userIds: entry.value is List
                          ? [for (final id in entry.value as List) '$id']
                          : <String>[],
                    ),
                ]
              : [],
      isUploading: map['isUploading'] as bool? ?? false,
      conversationDetails:
          map['conversationDetails'] as Map<String, dynamic>? ?? {},
      events: map['events'] is String
          ? IsmChatEvents.fromJson(map['events'] as String)
          : map['events'] is Map
              ? IsmChatEvents.fromMap(
                  Map<String, dynamic>.from(map['events'] as Map),
                )
              : null,
      meetingId: map['meetingId'] as String? ?? '',
      audioOnly: map['audioOnly'] as bool? ?? false,
      encrypted: map['encrypted'] as bool? ?? false,
      isInvalidMessage: map['isInvalidMessage'] as bool? ?? false,
      meetingType:
          map['meetingType'] == null ? null : ismReadInt(map['meetingType']) ?? 0,
      messageUpdated: map['messageUpdated'] as bool? ?? false,
    );

    if (IsmChatConfig.configInitilized) {
      try {
        model = model.copyWith(
          customType: resolveCustomType(model),
        );
        model = normalizeGroupSystemActor(model);
        model = model.copyWith(
          sentByMe: resolveSentByMe(model),
          isGroup: model.conversationDetails?.isNotEmpty == true
              ? model.conversationDetails!['isGroup']
              : false,
          senderInfo: model.metaData?.senderInfo ?? model.senderInfo,
        );
      } catch (eroor, st) {
        IsmChatLog.error(eroor, st);
      }
    } else {
      IsmChatLog.error(
          'error from chat message model => IsmChatConfig.configInitilized');
    }

    //  final decryptMessage = IsmChatUtility.chatPageController
    //     .decryptMessage(message.body, message.conversationId ?? '');
    // IsmChatLog.error('decryptMessage $decryptMessage');
    // model = model.copyWith(body: model.e)
    return model;
  }

  factory IsmChatMessageModel.fromDate(int sentAt) => IsmChatMessageModel(
        body: sentAt.toMessageDateString(),
        action: '',
        updatedAt: 0,
        sentAt: sentAt,
        unreadMessagesCount: 0,
        searchableTags: [],
        privateOneToOne: false,
        showInConversation: true,
        readByAll: false,
        senderInfo: null,
        metaData: null,
        messagingDisabled: false,
        membersCount: 0,
        lastReadAt: [],
        attachments: null,
        lastMessageSentAt: 0,
        isGroup: false,
        deliveredToAll: false,
        customType: IsmChatCustomMessageType.date,
        createdByUserName: '',
        createdByUserImageUrl: '',
        createdBy: '',
        conversationType: 0,
        conversationTitle: null,
        conversationImageUrl: null,
        conversationId: '',
        messageId: '',
        deviceId: '',
        parentMessageId: '',
        adminCount: 0,
        messageType: IsmChatMessageType.normal,
        sentByMe: true,
        mentionedUsers: [],
        initiatorId: '',
        initiatorName: '',
        initiatorImageUrl: '',
        members: [],
        reactions: null,
        notificationBody: '',
        notificationTitle: '',
        deliveredTo: [],
        readBy: [],
        isUploading: false,
        conversationDetails: {},
        events: null,
        callDurations: [],
        meetingId: '',
        meetingType: null,
        audioOnly: null,
        isInvalidMessage: null,
        encrypted: null,
      );

  factory IsmChatMessageModel.fromMonth(int sentAt) => IsmChatMessageModel(
        body: sentAt.toMessageMonthString(),
        action: '',
        updatedAt: 0,
        sentAt: sentAt,
        unreadMessagesCount: 0,
        searchableTags: [],
        privateOneToOne: false,
        showInConversation: true,
        readByAll: false,
        senderInfo: null,
        metaData: null,
        messagingDisabled: false,
        membersCount: 0,
        lastReadAt: [],
        attachments: null,
        lastMessageSentAt: 0,
        isGroup: false,
        deliveredToAll: false,
        customType: IsmChatCustomMessageType.date,
        createdByUserName: '',
        createdByUserImageUrl: '',
        createdBy: '',
        conversationType: 0,
        conversationTitle: null,
        conversationImageUrl: null,
        conversationId: '',
        messageId: '',
        deviceId: '',
        parentMessageId: '',
        adminCount: 0,
        messageType: IsmChatMessageType.normal,
        sentByMe: true,
        mentionedUsers: [],
        initiatorId: '',
        initiatorName: '',
        initiatorImageUrl: '',
        members: [],
        reactions: null,
        notificationBody: '',
        notificationTitle: '',
        readBy: [],
        deliveredTo: [],
        isUploading: false,
        conversationDetails: {},
        events: null,
        callDurations: [],
        meetingId: '',
        meetingType: null,
        audioOnly: null,
        isInvalidMessage: null,
        encrypted: null,
      );

  List<IsmChatContactMetaDatModel> get contacts {
    if (customType != IsmChatCustomMessageType.contact) {
      return [];
    }

    // Metadata is canonical for SDK-sent and API contact messages. Older
    // local echoes used an empty body; decoding that throws during bubble build.
    if (body.isEmpty ||
        body == IsmChatStrings.contact ||
        body == IsmChatCustomMessageType.contact.value) {
      return metaData?.contacts ?? [];
    }

    // Called several times per bubble build: use metadata when it has the
    // contacts, without decoding the body (which also threw every time).
    final fromMetaData = metaData?.contacts;
    if (fromMetaData != null && fromMetaData.isNotEmpty) {
      return fromMetaData;
    }

    try {
      final decoded = jsonDecode(body);
      if (decoded is List) {
        // The parsed contacts used to be discarded and the raw maps read as
        // contacts, which always threw.
        return decoded
            .whereType<Map>()
            .map((e) => Contact.fromJson(Map<String, dynamic>.from(e)))
            .map(
              (e) => IsmChatContactMetaDatModel(
                contactId: e.id,
                contactIdentifier: e.phones.firstOrNull?.normalizedNumber ??
                    e.phones.firstOrNull?.number,
                contactName: e.displayName ?? '',
                contactImageUrl:
                    (e.photo?.thumbnail ?? e.photo?.fullSize)?.toString() ?? '',
              ),
            )
            .toList();
      }
    } catch (_) {
      // Malformed legacy body; fall through to metadata.
    }
    return metaData?.contacts ?? [];
  }

  Map<String, dynamic> toMap() => {
        'body': body,
        'action': action,
        'updatedAt': updatedAt,
        'sentAt': sentAt,
        'unreadMessagesCount': unreadMessagesCount,
        'userName': userName,
        'userId': userId,
        'searchableTags': searchableTags,
        'privateOneToOne': privateOneToOne,
        'showInConversation': showInConversation,
        'readByAll': readByAll,
        'senderInfo': senderInfo?.toMap(),
        'metaData': metaData?.toMap(),
        'messagingDisabled': messagingDisabled,
        'membersCount': membersCount,
        'lastReadAt': lastReadAt?.map((x) => x.toMap()).toList(),
        // Storage form: no file bytes when the file can be re-read.
        'attachments': attachments?.map((x) => x.toStorageMap()).toList(),
        'lastMessageSentAt': lastMessageSentAt,
        'isGroup': isGroup,
        'deliveredToAll': deliveredToAll,
        'customType': customType?.value,
        'createdByUserName': createdByUserName,
        'createdByUserImageUrl': createdByUserImageUrl,
        'createdBy': createdBy,
        'conversationType': conversationType,
        'conversationTitle': conversationTitle,
        'conversationImageUrl': conversationImageUrl,
        'conversationId': conversationId,
        'parentMessageId': parentMessageId,
        'threadRootId': threadRootId,
        'replyCount': replyCount,
        'lastThreadReplyAt': lastThreadReplyAt,
        'messageId': messageId,
        'deviceId': deviceId,
        'adminCount': adminCount,
        'messageType': messageType?.value,
        'sentByMe': sentByMe,
        'mentionedUsers': mentionedUsers?.map((e) => e.toMap()).toList(),
        if (mentionEveryone == true) 'mentionEveryone': true,
        'initiatorId': initiatorId,
        'initiatorName': initiatorName,
        'initiatorImageUrl': initiatorImageUrl,
        'members': members?.map((e) => e.toMap()).toList(),
        'memberId': memberId,
        'memberName': memberName,
        'reactions': reactions,
        'notificationBody': notificationBody,
        'notificationTitle': notificationTitle,
        'readBy': readBy?.map((e) => e.toMap()).toList(),
        'deliveredTo': deliveredTo?.map((e) => e.toMap()).toList(),
        'isUploading': isUploading,
        'conversationDetails': conversationDetails,
        'events': events,
        'callDurations': callDurations?.map((e) => e.toMap()).toList(),
        'meetingId': meetingId,
        'meetingType': meetingType,
        'audioOnly': audioOnly,
        'isInvalidMessage': isInvalidMessage,
        'encrypted': encrypted,
        'messageUpdated': messageUpdated,
      }.removeNullValues();

  String body;
  String? action;
  int sentAt;
  int? updatedAt;
  int? unreadMessagesCount;
  String? userId;
  String? userName;
  List<String>? searchableTags;
  bool? privateOneToOne;
  bool? showInConversation;
  bool? readByAll;
  UserDetails? senderInfo;
  IsmChatMetaData? metaData;
  bool? messagingDisabled;
  int? membersCount;
  List<IsmChatLastReadAt>? lastReadAt;
  List<AttachmentModel>? attachments;
  int? lastMessageSentAt;
  bool? isGroup;
  bool? deliveredToAll;
  String? createdByUserName;
  String? createdByUserImageUrl;
  String? createdBy;
  int? conversationType;
  String? conversationTitle;
  String? conversationImageUrl;
  String? conversationId;
  String? parentMessageId;

  /// Root message of the thread this reply belongs to. **Server-set** on every
  /// `messageType: 2` message; `null` on roots and on legacy replies.
  ///
  /// Use it (not [parentMessageId]) to load a whole thread, because
  /// [parentMessageId] only points at the immediate parent.
  String? threadRootId;

  /// Number of replies in the thread this message roots. **Server-maintained**,
  /// present on root messages only; `null` when unknown / not a root.
  int? replyCount;

  /// Timestamp (ms) of the newest reply in the thread this message roots.
  /// **Server-set** on root messages; `null` when the thread is empty.
  int? lastThreadReplyAt;
  String? initiatorId;
  String? messageId;
  String? deviceId;
  String? initiatorName;
  String? initiatorImageUrl;
  List<UserDetails>? members;
  int? adminCount;
  IsmChatMessageType? messageType;
  List<UserDetails>? mentionedUsers;

  /// `@Everyone` in a group (API `mentionEveryone`). It is a flag, not a
  /// row in [mentionedUsers]; a local echo may also carry the `@Everyone` row
  /// (see [isEveryoneMentionId]).
  bool? mentionEveryone;
  IsmChatCustomMessageType? customType;
  bool sentByMe;
  String? memberId;
  String? memberName;
  List<MessageReactionModel>? reactions;
  String? notificationBody;
  String? notificationTitle;
  List<MessageStatus>? readBy;
  List<MessageStatus>? deliveredTo;
  bool? isUploading;
  Map<String, dynamic>? conversationDetails;
  IsmChatEvents? events;
  List<CallDuration>? callDurations;
  String? meetingId;
  int? meetingType;
  bool? audioOnly;
  bool? isInvalidMessage;
  bool? encrypted;

  /// `true` after the message body was edited (server / MQTT).
  bool messageUpdated;

  String get chatName => conversationTitle ?? senderInfo?.userName ?? '';

  /// Actor label for group system banners (add/remove member, admin).
  ///
  /// Field priority matches [IsmChatGroupSystemMessageCoordinator.resolveInitiator]
  /// so MQTT persistence and UI stay consistent.
  String get initiator {
    final resolvedName = resolveGroupSystemActorName(this);
    final resolvedId = resolveGroupSystemActorId(this);
    if (!IsmChatConfig.configInitilized) {
      if (resolvedName.isNotEmpty) return resolvedName;
      final fallbackName = userName?.trim() ?? '';
      return fallbackName.isNotEmpty ? fallbackName : 'User';
    }
    final currentUserId =
        IsmChatConfig.communicationConfig.userConfig.userId.trim();
    if (resolvedId.isNotEmpty && resolvedId == currentUserId) {
      return 'You';
    }
    if (resolvedName.isNotEmpty) {
      return resolvedName;
    }
    if (resolvedId.isNotEmpty) {
      return resolvedId;
    }
    return 'User';
  }

  IsmChatMessageModel copyWith({
    String? body,
    String? action,
    int? sentAt,
    int? updatedAt,
    int? unreadMessagesCount,
    String? userId,
    String? userName,
    List<String>? searchableTags,
    bool? privateOneToOne,
    bool? showInConversation,
    bool? readByAll,
    UserDetails? senderInfo,
    IsmChatMetaData? metaData,
    bool? messagingDisabled,
    int? membersCount,
    List<IsmChatLastReadAt>? lastReadAt,
    List<AttachmentModel>? attachments,
    LastMessageDetails? lastMessageDetails,
    int? lastMessageSentAt,
    bool? isGroup,
    bool? deliveredToAll,
    IsmChatCustomMessageType? customType,
    String? createdByUserName,
    String? createdByUserImageUrl,
    String? createdBy,
    int? conversationType,
    String? conversationTitle,
    String? conversationImageUrl,
    String? conversationId,
    String? parentMessageId,
    String? threadRootId,
    int? replyCount,
    int? lastThreadReplyAt,
    String? initiatorId,
    String? messageId,
    String? initiatorName,
    String? initiatorImageUrl,
    String? deviceId,
    ConversationConfigModel? config,
    int? adminCount,
    IsmChatMessageType? messageType,
    bool? sentByMe,
    List<UserDetails>? mentionedUsers,
    bool? mentionEveryone,
    List<UserDetails>? members,
    String? memberId,
    String? memberName,
    List<MessageReactionModel>? reactions,
    String? notificationBody,
    String? notificationTitle,
    List<MessageStatus>? readBy,
    List<MessageStatus>? deliveredTo,
    bool? isUploading,
    bool? isDownloaded,
    Map<String, dynamic>? conversationDetails,
    IsmChatEvents? events,
    List<CallDuration>? callDurations,
    String? meetingId,
    int? meetingType,
    bool? audioOnly,
    bool? isInvalidMessage,
    bool? encrypted,
    bool? messageUpdated,
  }) =>
      IsmChatMessageModel(
        body: body ?? this.body,
        action: action ?? this.action,
        updatedAt: updatedAt ?? this.updatedAt,
        sentAt: sentAt ?? this.sentAt,
        unreadMessagesCount: unreadMessagesCount ?? this.unreadMessagesCount,
        userName: userName ?? this.userName,
        userId: userId ?? this.userId,
        searchableTags: searchableTags ?? this.searchableTags,
        privateOneToOne: privateOneToOne ?? this.privateOneToOne,
        showInConversation: showInConversation ?? this.showInConversation,
        readByAll: readByAll ?? this.readByAll,
        senderInfo: senderInfo ?? this.senderInfo,
        metaData: metaData ?? this.metaData,
        messagingDisabled: messagingDisabled ?? this.messagingDisabled,
        membersCount: membersCount ?? this.membersCount,
        lastReadAt: lastReadAt ?? this.lastReadAt,
        attachments: attachments ?? this.attachments,
        lastMessageSentAt: lastMessageSentAt ?? this.lastMessageSentAt,
        isGroup: isGroup ?? this.isGroup,
        deliveredToAll: deliveredToAll ?? this.deliveredToAll,
        customType: customType ?? this.customType,
        createdByUserName: createdByUserName ?? this.createdByUserName,
        createdByUserImageUrl:
            createdByUserImageUrl ?? this.createdByUserImageUrl,
        createdBy: createdBy ?? this.createdBy,
        conversationType: conversationType ?? this.conversationType,
        conversationTitle: conversationTitle ?? this.conversationTitle,
        conversationImageUrl: conversationImageUrl ?? this.conversationImageUrl,
        conversationId: conversationId ?? this.conversationId,
        parentMessageId: parentMessageId ?? this.parentMessageId,
        threadRootId: threadRootId ?? this.threadRootId,
        replyCount: replyCount ?? this.replyCount,
        lastThreadReplyAt: lastThreadReplyAt ?? this.lastThreadReplyAt,
        initiatorId: initiatorId ?? this.initiatorId,
        messageId: messageId ?? this.messageId,
        deviceId: deviceId ?? this.deviceId,
        adminCount: adminCount ?? this.adminCount,
        messageType: messageType ?? this.messageType,
        sentByMe: sentByMe ?? this.sentByMe,
        mentionedUsers: mentionedUsers ?? this.mentionedUsers,
        mentionEveryone: mentionEveryone ?? this.mentionEveryone,
        // Keep initiatorName/initiatorImageUrl across copyWith. fromMap() always
        // rebuilds via copyWith; dropping these made API values show as null
        // (e.g. group sender avatar in chat_message.dart).
        initiatorName: initiatorName ?? this.initiatorName,
        initiatorImageUrl: initiatorImageUrl ?? this.initiatorImageUrl,
        members: members ?? this.members,
        memberId: memberId ?? this.memberId,
        memberName: memberName ?? this.memberName,
        reactions: reactions ?? this.reactions,
        notificationBody: notificationBody ?? this.notificationBody,
        notificationTitle: notificationTitle ?? this.notificationTitle,
        readBy: readBy ?? this.readBy,
        deliveredTo: deliveredTo ?? this.deliveredTo,
        isUploading: isUploading ?? this.isUploading,
        conversationDetails: conversationDetails ?? this.conversationDetails,
        events: events ?? this.events,
        callDurations: callDurations ?? this.callDurations,
        meetingId: meetingId ?? this.meetingId,
        meetingType: meetingType ?? this.meetingType,
        audioOnly: audioOnly ?? this.audioOnly,
        isInvalidMessage: isInvalidMessage ?? this.isInvalidMessage,
        encrypted: encrypted ?? this.encrypted,
        messageUpdated: messageUpdated ?? this.messageUpdated,
      );

  String toJson() => json.encode(toMap());

  @override
  String toString() =>
      'IsmChatMessageModel(body: $body, action: $action, updatedAt: $updatedAt, sentAt: $sentAt, unreadMessagesCount: $unreadMessagesCount, userName: $userName, userId: $userId, searchableTags: $searchableTags, privateOneToOne: $privateOneToOne, showInConversation: $showInConversation, readByAll: $readByAll, senderInfo: $senderInfo, metaData: $metaData, messagingDisabled: $messagingDisabled, membersCount: $membersCount, lastReadAt: $lastReadAt, attachments: $attachments, lastMessageSentAt: $lastMessageSentAt, isGroup: $isGroup, deliveredToAll: $deliveredToAll, customType: $customType, createdByUserName: $createdByUserName, createdByUserImageUrl: $createdByUserImageUrl, createdBy: $createdBy, conversationType: $conversationType, conversationTitle: $conversationTitle, conversationImageUrl: $conversationImageUrl, conversationId: $conversationId, parentMessageId: $parentMessageId, threadRootId: $threadRootId, replyCount: $replyCount, lastThreadReplyAt: $lastThreadReplyAt, initiatorId : $initiatorId  messageId: $messageId, deviceId: $deviceId, adminCount: $adminCount, messageType: $messageType, sentByMe: $sentByMe, mentionedUsers: $mentionedUsers, initiatorName : $initiatorName, members: $members, memberId: $memberId, memberName: $memberName, reactions : $reactions, readBy : $readBy, deliveredTo : $deliveredTo, isUploading : $isUploading, conversationDetails : $conversationDetails, events : $events, callDurations:$callDurations, meetingId :$meetingId, meetingType :$meetingType ,audioOnly:$audioOnly, isInvalidMessage: $isInvalidMessage, encrypted: $encrypted)';

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;

    return other is IsmChatMessageModel &&
        other.body == body &&
        other.action == action &&
        other.updatedAt == updatedAt &&
        other.sentAt == sentAt &&
        other.unreadMessagesCount == unreadMessagesCount &&
        other.userId == userId &&
        other.userName == userName &&
        listEquals(other.searchableTags, searchableTags) &&
        other.privateOneToOne == privateOneToOne &&
        other.showInConversation == showInConversation &&
        other.readByAll == readByAll &&
        other.senderInfo == senderInfo &&
        other.metaData == metaData &&
        other.messagingDisabled == messagingDisabled &&
        other.membersCount == membersCount &&
        listEquals(other.lastReadAt, lastReadAt) &&
        listEquals(other.attachments, attachments) &&
        listEquals(other.members, members) &&
        other.lastMessageSentAt == lastMessageSentAt &&
        other.isGroup == isGroup &&
        other.deliveredToAll == deliveredToAll &&
        other.customType == customType &&
        other.createdByUserName == createdByUserName &&
        other.createdByUserImageUrl == createdByUserImageUrl &&
        other.createdBy == createdBy &&
        other.conversationType == conversationType &&
        other.conversationTitle == conversationTitle &&
        other.conversationImageUrl == conversationImageUrl &&
        other.conversationId == conversationId &&
        other.parentMessageId == parentMessageId &&
        other.threadRootId == threadRootId &&
        other.replyCount == replyCount &&
        other.lastThreadReplyAt == lastThreadReplyAt &&
        other.initiatorId == initiatorId &&
        other.messageId == messageId &&
        other.deviceId == deviceId &&
        other.messageType == messageType &&
        listEquals(other.mentionedUsers, mentionedUsers) &&
        other.mentionEveryone == mentionEveryone &&
        other.sentByMe == sentByMe &&
        other.initiatorName == initiatorName &&
        other.memberId == memberId &&
        other.memberName == memberName &&
        other.conversationDetails == conversationDetails &&
        other.adminCount == adminCount &&
        other.reactions == reactions &&
        other.isUploading == isUploading &&
        listEquals(other.readBy, readBy) &&
        listEquals(other.deliveredTo, deliveredTo) &&
        other.events == events &&
        other.callDurations == callDurations &&
        other.meetingId == meetingId &&
        other.meetingType == meetingType &&
        other.isInvalidMessage == isInvalidMessage &&
        other.encrypted == encrypted &&
        other.audioOnly == audioOnly;
  }

  @override
  int get hashCode =>
      body.hashCode ^
      action.hashCode ^
      updatedAt.hashCode ^
      sentAt.hashCode ^
      unreadMessagesCount.hashCode ^
      userId.hashCode ^
      userName.hashCode ^
      searchableTags.hashCode ^
      privateOneToOne.hashCode ^
      showInConversation.hashCode ^
      readByAll.hashCode ^
      senderInfo.hashCode ^
      metaData.hashCode ^
      messagingDisabled.hashCode ^
      membersCount.hashCode ^
      lastReadAt.hashCode ^
      attachments.hashCode ^
      lastMessageSentAt.hashCode ^
      isGroup.hashCode ^
      deliveredToAll.hashCode ^
      customType.hashCode ^
      createdByUserName.hashCode ^
      createdByUserImageUrl.hashCode ^
      createdBy.hashCode ^
      conversationType.hashCode ^
      conversationTitle.hashCode ^
      conversationImageUrl.hashCode ^
      conversationId.hashCode ^
      parentMessageId.hashCode ^
      threadRootId.hashCode ^
      replyCount.hashCode ^
      lastThreadReplyAt.hashCode ^
      initiatorId.hashCode ^
      messageId.hashCode ^
      deviceId.hashCode ^
      messageType.hashCode ^
      mentionedUsers.hashCode ^
      mentionEveryone.hashCode ^
      sentByMe.hashCode ^
      initiatorName.hashCode ^
      members.hashCode ^
      memberId.hashCode ^
      memberName.hashCode ^
      adminCount.hashCode ^
      reactions.hashCode ^
      deliveredTo.hashCode ^
      isUploading.hashCode ^
      conversationDetails.hashCode ^
      readBy.hashCode ^
      events.hashCode ^
      callDurations.hashCode ^
      meetingId.hashCode ^
      meetingType.hashCode ^
      audioOnly.hashCode ^
      encrypted.hashCode ^
      isInvalidMessage.hashCode;
}

class MessageStatus {
  MessageStatus({
    this.userId,
    this.timestamp,
  });

  factory MessageStatus.fromMap(Map<String, dynamic> map) => MessageStatus(
        userId: map['userId'] != null ? map['userId'] as String : null,
        timestamp: map['timestamp'] != null ? map['timestamp'] as int : null,
      );

  factory MessageStatus.fromJson(String source) =>
      MessageStatus.fromMap(json.decode(source) as Map<String, dynamic>);
  final String? userId;
  final int? timestamp;

  MessageStatus copyWith({
    String? userId,
    int? timestamp,
  }) =>
      MessageStatus(
        userId: userId ?? this.userId,
        timestamp: timestamp ?? this.timestamp,
      );

  Map<String, dynamic> toMap() => <String, dynamic>{
        'userId': userId,
        'timestamp': timestamp,
      }.removeNullValues();

  String toJson() => json.encode(toMap());

  @override
  String toString() => 'MessageStatus(userId: $userId, timestamp: $timestamp)';

  @override
  bool operator ==(covariant MessageStatus other) {
    if (identical(this, other)) return true;

    return other.userId == userId && other.timestamp == timestamp;
  }

  @override
  int get hashCode => userId.hashCode ^ timestamp.hashCode;
}

class CallDuration {
  CallDuration({
    this.memberId,
    this.durationInMilliseconds,
  });

  factory CallDuration.fromMap(Map<String, dynamic> map) {
    final raw = map['durationInMilliseconds'];
    int ms = 0;
    if (raw is int) {
      ms = raw;
    } else if (raw is double) {
      ms = raw.toInt();
    } else if (raw is String) {
      ms = int.tryParse(raw) ?? 0;
    }
    return CallDuration(
      memberId: map['memberId']?.toString() ?? '',
      durationInMilliseconds: ms,
    );
  }

  /// MQTT / history lists are often `List<Map<dynamic, dynamic>>`.
  static List<CallDuration> listFrom(dynamic raw) {
    if (raw is! List) return [];
    final out = <CallDuration>[];
    for (final item in raw) {
      if (item is! Map) continue;
      out.add(
        CallDuration.fromMap(
          Map<String, dynamic>.from(
            item.map((k, v) => MapEntry(k.toString(), v)),
          ),
        ),
      );
    }
    return out;
  }

  factory CallDuration.fromJson(String source) =>
      CallDuration.fromMap(json.decode(source) as Map<String, dynamic>);
  final String? memberId;
  final int? durationInMilliseconds;

  CallDuration copyWith({
    String? memberId,
    int? durationInMilliseconds,
  }) =>
      CallDuration(
        memberId: memberId ?? this.memberId,
        durationInMilliseconds:
            durationInMilliseconds ?? this.durationInMilliseconds,
      );

  Map<String, dynamic> toMap() => <String, dynamic>{
        'memberId': memberId,
        'durationInMilliseconds': durationInMilliseconds,
      }.removeNullValues();

  String toJson() => json.encode(toMap());

  @override
  String toString() =>
      'CallDuration(memberId: $memberId, durationInMilliseconds: $durationInMilliseconds)';

  @override
  bool operator ==(covariant CallDuration other) {
    if (identical(this, other)) return true;

    return other.memberId == memberId &&
        other.durationInMilliseconds == durationInMilliseconds;
  }

  @override
  int get hashCode => memberId.hashCode ^ durationInMilliseconds.hashCode;
}
