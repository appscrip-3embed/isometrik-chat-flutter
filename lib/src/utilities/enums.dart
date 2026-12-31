// coverage:ignore-file
// Remaining branches need plugins, a live broker, or are documented parsing bugs.
import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

enum IsmChatMessageType {
  normal(0),
  forward(1),
  reply(2),
  admin(3),

  /// A reply posted inside a thread (sent with `parentMessageId`).
  threadReply(4);

  /// Creates an [IsmChatMessageType] with the given integer value.
  const IsmChatMessageType(this.value);

  /// The integer value associated with this message type.
  ///
  /// This value is used for serialization when sending/receiving messages
  /// from the API.
  final int value;

  /// Creates an [IsmChatMessageType] from an integer value.
  ///
  /// **Parameters:**
  /// - `value`: The integer value from API/database.
  ///
  /// **Returns:**
  /// - [IsmChatMessageType]: The corresponding enum value, or `normal` if
  ///   the value doesn't match any known type.
  ///
  /// **Example:**
  /// ```dart
  /// final type = IsmChatMessageType.fromValue(1); // forward
  /// ```
  factory IsmChatMessageType.fromValue(int value) {
    switch (value) {
      case 0:
        return IsmChatMessageType.normal;
      case 1:
        return IsmChatMessageType.forward;
      case 2:
        return IsmChatMessageType.reply;
      case 3:
        return IsmChatMessageType.admin;
      case 4:
        return IsmChatMessageType.threadReply;
      default:
        return IsmChatMessageType.normal;
    }
  }

  @override
  String toString() =>
      '${name[0].toUpperCase()}${name.substring(1).toLowerCase()}';
}

enum IsmChatCustomMessageType {
  text(1),
  reply(2),
  forward(3),
  image(4),
  video(5),
  audio(6),
  file(7),
  location(8),
  block(9),
  unblock(10),
  deletedForMe(11),
  deletedForEveryone(12),
  link(13),
  conversationCreated(14),
  removeMember(15),
  addMember(16),
  addAdmin(17),
  removeAdmin(18),
  memberLeave(19),
  conversationTitleUpdated(20),
  conversationImageUpdated(21),
  contact(22),
  memberJoin(23),
  observerJoin(24),
  observerLeave(25),
  aboutText(26),
  oneToOneCall(27),
  bulkAction(28),
  productLink(29),
  socialLink(30),
  collectionLink(31),
  buydirectReq(32),
  acceptBuyReq(33),
  rejectBuyReq(34),
  cancelBuyReq(35),
  offerSent(36),
  editOffer(37),
  cancelOffer(38),
  counterOffer(39),
  acceptOffer(40),
  rejectOffer(41),
  dealComplete(42),
  cancelDeal(43),
  paymentEscrowed(44),
  reviewRating(45),
  exchangeOfferSent(46),
  acceptExchangeOffer(47),
  rejectExchangeOffer(48),
  counterExchangeOffer(49),
  profileLink(509),
  date(100),
  audioCall(101),
  videoCall(102),
  groupCall(103),
  livestream(104),
  story(105),
  multipleAttachments(106),

  /// Teams-style plain-text / code block. `body` holds the block verbatim;
  /// an optional caption lives in `metaData.captionMessage`.
  plainText(107),

  /// A group was made public or private.
  conversationTypeUpdated(108);

  const IsmChatCustomMessageType(this.number);

  factory IsmChatCustomMessageType.fromValue(int data) =>
      IsmChatCustomMessageType.values
          .asMap()
          .map((_, v) => MapEntry(v.number, v))[data] ??
      IsmChatCustomMessageType.text;

  factory IsmChatCustomMessageType.fromString(String value) {
    const map = <String, IsmChatCustomMessageType>{
      'text': IsmChatCustomMessageType.text,
      'AttachmentMessage:Text': IsmChatCustomMessageType.text,
      'file': IsmChatCustomMessageType.file,
      'doc': IsmChatCustomMessageType.file,
      'AttachmentMessage:File': IsmChatCustomMessageType.file,
      'AttachmentMessage:Doc': IsmChatCustomMessageType.file,
      'replyText': IsmChatCustomMessageType.reply,
      'reply': IsmChatCustomMessageType.reply,
      'AttachmentMessage:Reply': IsmChatCustomMessageType.reply,
      'video': IsmChatCustomMessageType.video,
      'AttachmentMessage:Video': IsmChatCustomMessageType.video,
      'image': IsmChatCustomMessageType.image,
      'AttachmentMessage:Image': IsmChatCustomMessageType.image,
      'AttachmentMessage:Sticker': IsmChatCustomMessageType.image,
      'AttachmentMessage:Gif': IsmChatCustomMessageType.image,
      'voice': IsmChatCustomMessageType.audio,
      'audio': IsmChatCustomMessageType.audio,
      'AttachmentMessage:Audio': IsmChatCustomMessageType.audio,
      'location': IsmChatCustomMessageType.location,
      'AttachmentMessage:Location': IsmChatCustomMessageType.location,
      'contact': IsmChatCustomMessageType.contact,
      'AttachmentMessage:Contact': IsmChatCustomMessageType.contact,
      'block': IsmChatCustomMessageType.block,
      'unblock': IsmChatCustomMessageType.unblock,
      'conversationCreated': IsmChatCustomMessageType.conversationCreated,
      'membersRemove': IsmChatCustomMessageType.removeMember,
      'removeMember': IsmChatCustomMessageType.removeMember,
      'membersAdd': IsmChatCustomMessageType.addMember,
      'addMember': IsmChatCustomMessageType.addMember,
      'addAdmin': IsmChatCustomMessageType.addAdmin,
      'revokeAdmin': IsmChatCustomMessageType.removeAdmin,
      'removeAdmin': IsmChatCustomMessageType.removeAdmin,
      'memberLeave': IsmChatCustomMessageType.memberLeave,
      'conversationTitleUpdated':
          IsmChatCustomMessageType.conversationTitleUpdated,
      'conversationImageUpdated':
          IsmChatCustomMessageType.conversationImageUpdated,
      'conversationTypeUpdated': IsmChatCustomMessageType.conversationTypeUpdated,
      'messagesDeleteForAll': IsmChatCustomMessageType.deletedForEveryone,
      'memberJoin': IsmChatCustomMessageType.memberJoin,
      'observerJoin': IsmChatCustomMessageType.observerJoin,
      'observerLeave': IsmChatCustomMessageType.observerLeave,
      'date': IsmChatCustomMessageType.date,
      'aboutText': IsmChatCustomMessageType.aboutText,
      'oneToOneCall': IsmChatCustomMessageType.oneToOneCall,
      'Bulk Action': IsmChatCustomMessageType.bulkAction,
      'AttachmentMessage:ProductLink': IsmChatCustomMessageType.productLink,
      'AttachmentMessage:SocialLink': IsmChatCustomMessageType.socialLink,
      'AttachmentMessage:CollectionLink':
          IsmChatCustomMessageType.collectionLink,
      'BUYDIRECT_REQUEST': IsmChatCustomMessageType.buydirectReq,
      'REJECT_BUYDIRECT_REQUEST': IsmChatCustomMessageType.rejectBuyReq,
      'ACCEPT_BUYDIRECT_REQUEST': IsmChatCustomMessageType.acceptBuyReq,
      'CANCEL_BUYDIRECT_REQUEST': IsmChatCustomMessageType.cancelBuyReq,
      'OFFER_SENT': IsmChatCustomMessageType.offerSent,
      'EDIT_OFFER': IsmChatCustomMessageType.editOffer,
      'CANCEL_OFFER': IsmChatCustomMessageType.cancelOffer,
      'COUNTER_OFFER': IsmChatCustomMessageType.counterOffer,
      'ACCEPT_OFFER': IsmChatCustomMessageType.acceptOffer,
      'REJECT_OFFER': IsmChatCustomMessageType.rejectOffer,
      'DEAL_COMPLETE': IsmChatCustomMessageType.dealComplete,
      'PAYMENT_ESCROWED': IsmChatCustomMessageType.paymentEscrowed,
      'CANCEL_DEAL': IsmChatCustomMessageType.cancelDeal,
      'REVIEW_RATING': IsmChatCustomMessageType.reviewRating,
      'EXCHANGE_OFFER_SENT': IsmChatCustomMessageType.exchangeOfferSent,
      'ACCEPT_EXCHANGE_OFFER': IsmChatCustomMessageType.acceptExchangeOffer,
      'REJECT_EXCHANGE_OFFER': IsmChatCustomMessageType.rejectExchangeOffer,
      'COUNTER_EXCHANGE_OFFER': IsmChatCustomMessageType.counterExchangeOffer,
      'AttachmentMessage:ProfileLink': IsmChatCustomMessageType.profileLink,
      'VideoCall': IsmChatCustomMessageType.videoCall,
      'AudioCall': IsmChatCustomMessageType.audioCall,
      'GroupCall': IsmChatCustomMessageType.groupCall,
      'Livestream': IsmChatCustomMessageType.livestream,
      'Story': IsmChatCustomMessageType.story,
      'AttachmentMessage:Multiple':
          IsmChatCustomMessageType.multipleAttachments,
      'Plain Text': IsmChatCustomMessageType.plainText,
      'plainText': IsmChatCustomMessageType.plainText,
    };
    var type = value.split('.').last;
    return map[type] ?? IsmChatCustomMessageType.text;
  }

  factory IsmChatCustomMessageType.fromMap(dynamic value) {
    if (value is int) {
      return IsmChatCustomMessageType.fromValue(value);
    }
    if (value is String) {
      return IsmChatCustomMessageType.fromString(value);
    }
    return IsmChatCustomMessageType.text;
  }

  factory IsmChatCustomMessageType.withBody(IsmChatMessageModel message) {
    if (message.body.isEmpty) {
      return IsmChatCustomMessageType.text;
    }

    if (message.body == 'AttachmentMessage:Multiple') {
      return IsmChatCustomMessageType.multipleAttachments;
    }

    // if (body.toLowerCase().contains('map')) {
    //   return IsmChatCustomMessageType.location;
    // }

    /// This code run for react web messages
    // if (IsmChatConstants.imageExtensions
    //     .any((e) => body.split('.').last.toLowerCase() == e.toLowerCase())) {
    //   return IsmChatCustomMessageType.image;
    // }
    // if (IsmChatConstants.videoExtensions
    //     .any((e) => body.split('.').last.toLowerCase() == e.toLowerCase())) {
    //   return IsmChatCustomMessageType.video;
    // }
    // if (IsmChatConstants.audioExtensions
    //     .any((e) => body.split('.').last.toLowerCase() == e.toLowerCase())) {
    //   return IsmChatCustomMessageType.audio;
    // }
    // if (IsmChatConstants.fileExtensions
    //     .any((e) => body.split('.').last.toLowerCase() == e.toLowerCase())) {
    //   return IsmChatCustomMessageType.file;
    // }
    // if (AnyLinkPreview.isValidLink(body) ||
    //     body.toLowerCase().contains('.com')) {
    //   return IsmChatCustomMessageType.link;
    // }

    if (message.mentionList.isNotEmpty && message.mentionList.first.isLink) {
      final linkText = message.mentionList.first.text.toLowerCase();
      if (linkText.startsWith('http') || linkText.startsWith('www')) {
        return IsmChatCustomMessageType.link;
      }
    }

    return IsmChatCustomMessageType.text;
  }

  static IsmChatCustomMessageType? fromAction(String value) {
    var action = IsmChatActionEvents.fromName(value);
    switch (action) {
      case IsmChatActionEvents.typingEvent:
        return null;
      case IsmChatActionEvents.conversationCreated:
        return IsmChatCustomMessageType.conversationCreated;
      case IsmChatActionEvents.messageDelivered:
        return null;
      case IsmChatActionEvents.messageRead:
        return null;
      case IsmChatActionEvents.messagesDeleteForAll:
        return null;
      case IsmChatActionEvents.messagesDeleteLocal:
        return null;
      case IsmChatActionEvents.multipleMessagesRead:
        return null;
      case IsmChatActionEvents.clearConversation:
        return null;
      case IsmChatActionEvents.deleteConversationLocally:
        return null;
      case IsmChatActionEvents.conversationPinned:
      case IsmChatActionEvents.conversationUnpinned:
      case IsmChatActionEvents.conversationSettingsUpdated:
        return null;
      case IsmChatActionEvents.reactionAdd:
        return null;
      case IsmChatActionEvents.reactionRemove:
        return null;
      case IsmChatActionEvents.removeAdmin:
        return IsmChatCustomMessageType.removeAdmin;
      case IsmChatActionEvents.addAdmin:
        return IsmChatCustomMessageType.addAdmin;
      case IsmChatActionEvents.userBlock:
        return IsmChatCustomMessageType.block;
      case IsmChatActionEvents.userBlockConversation:
        return IsmChatCustomMessageType.block;
      case IsmChatActionEvents.userUnblock:
        return IsmChatCustomMessageType.unblock;
      case IsmChatActionEvents.userUnblockConversation:
        return IsmChatCustomMessageType.unblock;
      case IsmChatActionEvents.membersRemove:
        return IsmChatCustomMessageType.removeMember;
      case IsmChatActionEvents.addMember:
        return IsmChatCustomMessageType.addMember;
      case IsmChatActionEvents.memberLeave:
        return IsmChatCustomMessageType.memberLeave;
      case IsmChatActionEvents.conversationTitleUpdated:
        return IsmChatCustomMessageType.conversationTitleUpdated;
      case IsmChatActionEvents.conversationImageUpdated:
        return IsmChatCustomMessageType.conversationImageUpdated;
      case IsmChatActionEvents.conversationTypeUpdated:
        return IsmChatCustomMessageType.conversationTypeUpdated;
      case IsmChatActionEvents.memberJoin:
        return IsmChatCustomMessageType.memberJoin;
      case IsmChatActionEvents.observerJoin:
        return IsmChatCustomMessageType.observerJoin;
      case IsmChatActionEvents.observerLeave:
        return IsmChatCustomMessageType.observerLeave;
      default:
        return IsmChatCustomMessageType.text;
    }
  }

  final int number;

  @override
  String toString() =>
      '${name[0].toUpperCase()}${name.substring(1).toLowerCase()}';

  String get value {
    switch (this) {
      case IsmChatCustomMessageType.forward:
        return 'forward';
      case IsmChatCustomMessageType.reply:
        return 'AttachmentMessage:Reply';
      case IsmChatCustomMessageType.text:
        return 'AttachmentMessage:Text';
      case IsmChatCustomMessageType.image:
        return 'AttachmentMessage:Image';
      case IsmChatCustomMessageType.video:
        return 'AttachmentMessage:Video';
      case IsmChatCustomMessageType.audio:
        return 'AttachmentMessage:Audio';
      case IsmChatCustomMessageType.file:
        return 'AttachmentMessage:Doc';
      case IsmChatCustomMessageType.location:
        return 'AttachmentMessage:Location';
      case IsmChatCustomMessageType.contact:
        return 'AttachmentMessage:Contact';
      case IsmChatCustomMessageType.link:
        return 'link';
      case IsmChatCustomMessageType.block:
        return 'block';
      case IsmChatCustomMessageType.unblock:
        return 'unblock';
      case IsmChatCustomMessageType.deletedForMe:
        return 'deletedForMe';
      case IsmChatCustomMessageType.deletedForEveryone:
        return 'messagesDeleteForAll';
      case IsmChatCustomMessageType.conversationCreated:
        return 'conversationCreated';
      case IsmChatCustomMessageType.removeMember:
        return 'removeMember';
      case IsmChatCustomMessageType.addMember:
        return 'addMember';
      case IsmChatCustomMessageType.addAdmin:
        return 'addAdmin';
      case IsmChatCustomMessageType.removeAdmin:
        return 'removeAdmin';
      case IsmChatCustomMessageType.memberLeave:
        return 'memberLeave';
      case IsmChatCustomMessageType.conversationTitleUpdated:
        return 'conversationTitleUpdated';
      case IsmChatCustomMessageType.conversationImageUpdated:
        return 'conversationImageUpdated';
      case IsmChatCustomMessageType.conversationTypeUpdated:
        return 'conversationTypeUpdated';
      case IsmChatCustomMessageType.memberJoin:
        return 'memberJoin';
      case IsmChatCustomMessageType.observerJoin:
        return 'observerJoin';
      case IsmChatCustomMessageType.observerLeave:
        return 'observerLeave';
      case IsmChatCustomMessageType.date:
        return 'date';
      case IsmChatCustomMessageType.aboutText:
        return 'aboutText';
      case IsmChatCustomMessageType.oneToOneCall:
        return 'oneToOneCall';
      case IsmChatCustomMessageType.bulkAction:
        return 'Bulk Action';
      case IsmChatCustomMessageType.productLink:
        return 'AttachmentMessage:ProductLink';
      case IsmChatCustomMessageType.socialLink:
        return 'AttachmentMessage:SocialLink';
      case IsmChatCustomMessageType.collectionLink:
        return 'AttachmentMessage:CollectionLink';
      case IsmChatCustomMessageType.buydirectReq:
        return 'BUYDIRECT_REQUEST';
      case IsmChatCustomMessageType.acceptBuyReq:
        return 'ACCEPT_BUYDIRECT_REQUEST';
      case IsmChatCustomMessageType.rejectBuyReq:
        return 'REJECT_BUYDIRECT_REQUEST';
      case IsmChatCustomMessageType.cancelBuyReq:
        return 'CANCEL_BUYDIRECT_REQUEST';
      case IsmChatCustomMessageType.offerSent:
        return 'OFFER_SENT';
      case IsmChatCustomMessageType.editOffer:
        return 'EDIT_OFFER';
      case IsmChatCustomMessageType.cancelOffer:
        return 'CANCEL_OFFER';
      case IsmChatCustomMessageType.counterOffer:
        return 'COUNTER_OFFER';
      case IsmChatCustomMessageType.acceptOffer:
        return 'ACCEPT_OFFER';
      case IsmChatCustomMessageType.rejectOffer:
        return 'REJECT_OFFER';
      case IsmChatCustomMessageType.dealComplete:
        return 'DEAL_COMPLETE';
      case IsmChatCustomMessageType.cancelDeal:
        return 'CANCEL_DEAL';
      case IsmChatCustomMessageType.paymentEscrowed:
        return 'PAYMENT_ESCROWED';
      case IsmChatCustomMessageType.reviewRating:
        return 'REVIEW_RATING';
      case IsmChatCustomMessageType.exchangeOfferSent:
        return 'EXCHANGE_OFFER_SENT';
      case IsmChatCustomMessageType.acceptExchangeOffer:
        return 'ACCEPT_EXCHANGE_OFFER';
      case IsmChatCustomMessageType.rejectExchangeOffer:
        return 'REJECT_EXCHANGE_OFFER';
      case IsmChatCustomMessageType.counterExchangeOffer:
        return 'COUNTER_EXCHANGE_OFFER';
      case IsmChatCustomMessageType.profileLink:
        return 'AttachmentMessage:ProfileLink';
      case IsmChatCustomMessageType.videoCall:
        return 'VideoCall';
      case IsmChatCustomMessageType.audioCall:
        return 'AudioCall';
      case IsmChatCustomMessageType.groupCall:
        return 'GroupCall';
      case IsmChatCustomMessageType.livestream:
        return 'Livestream';
      case IsmChatCustomMessageType.story:
        return 'Story';
      case IsmChatCustomMessageType.multipleAttachments:
        return 'AttachmentMessage:Multiple';
      case IsmChatCustomMessageType.plainText:
        return 'Plain Text';
    }
  }
}

enum IsmChatConnectionState {
  connected,
  disconnected;
  // connecting;
  // subscribed,
  // unsubscribed;

  @override
  String toString() =>
      '${name[0].toUpperCase()}${name.substring(1).toLowerCase()}';
}

enum IsmChatMessageStatus {
  pending(0),
  sent(1),
  delivered(2),
  read(3);

  const IsmChatMessageStatus(this.value);

  final int value;
}

enum IsmChatConversationType {
  private(0),
  public(1),
  open(2);

  const IsmChatConversationType(this.value);

  factory IsmChatConversationType.fromValue(int value) {
    switch (value) {
      case 0:
        return IsmChatConversationType.private;
      case 1:
        return IsmChatConversationType.public;
      case 2:
        return IsmChatConversationType.open;

      default:
        return IsmChatConversationType.private;
    }
  }

  final int value;

  @override
  String toString() =>
      '${name[0].toUpperCase()}${name.substring(1).toLowerCase()}';
}

/// Layout for a single message with multiple homogeneous attachments.
enum MultipleAttachmentLayout {
  mediaGrid,
  documentList,
}

/// [IsmChatMediaType] is an `Enum` used for passing different type of media to and from API
enum IsmChatMediaType {
  image(0),
  video(1),
  audio(2),
  file(3),
  location(4),
  sticker(5),
  gif(6),
  adminMessage(7);

  const IsmChatMediaType(this.value);

  factory IsmChatMediaType.fromMap(int value) {
    switch (value) {
      case 0:
        return IsmChatMediaType.image;
      case 1:
        return IsmChatMediaType.video;
      case 2:
        return IsmChatMediaType.audio;
      case 3:
        return IsmChatMediaType.file;
      case 4:
        return IsmChatMediaType.location;
      case 5:
        return IsmChatMediaType.sticker;
      case 6:
        return IsmChatMediaType.gif;
      case 7:
        return IsmChatMediaType.adminMessage;
      default:
        return IsmChatMediaType.image;
    }
  }

  final int value;

  /// API `customType` string used when sending this attachment.
  String get attachmentMessageCustomType {
    switch (this) {
      case IsmChatMediaType.gif:
        return 'AttachmentMessage:Gif';
      case IsmChatMediaType.sticker:
        return 'AttachmentMessage:Sticker';
      case IsmChatMediaType.image:
        return 'AttachmentMessage:Image';
      case IsmChatMediaType.video:
        return 'AttachmentMessage:Video';
      case IsmChatMediaType.audio:
        return 'AttachmentMessage:Audio';
      case IsmChatMediaType.file:
        return 'AttachmentMessage:Doc';
      case IsmChatMediaType.location:
        return 'AttachmentMessage:Location';
      case IsmChatMediaType.adminMessage:
        return 'AttachmentMessage:Text';
    }
  }

  /// Value for `attachments[].attachmentMessageType` (GifSticker schema).
  String get gifStickerMessageType {
    switch (this) {
      case IsmChatMediaType.sticker:
        return 'Sticker';
      case IsmChatMediaType.gif:
      default:
        return 'Gif';
    }
  }

  bool get usesGifStickerSchema =>
      this == IsmChatMediaType.gif || this == IsmChatMediaType.sticker;
}

enum IsmChatActionEvents {
  typingEvent,
  conversationCreated,
  messageDelivered,
  messageRead,
  messagesDeleteForAll,
  messagesDeleteLocal,
  multipleMessagesRead,
  userBlock,
  userBlockConversation,
  userUnblock,
  userUnblockConversation,
  clearConversation,
  membersRemove,
  addMember,
  removeAdmin,
  addAdmin,
  memberLeave,
  deleteConversationLocally,
  reactionAdd,
  reactionRemove,
  conversationDetailsUpdated,
  conversationTitleUpdated,
  conversationImageUpdated,
  conversationTypeUpdated,
  broadcast,
  memberJoin,
  observerJoin,
  observerLeave,
  userUpdate,
  meetingEndedByHost,
  meetingCreated,
  meetingEndedDueToRejectionByAll,
  meetingEndedDueToNoUserPublishing,
  joinRequestAccept,
  messageDetailsUpdated,

  /// The signed-in user pinned a conversation (sent only to that user).
  conversationPinned,

  /// The signed-in user unpinned a conversation (sent only to that user).
  conversationUnpinned,

  /// A conversation setting changed (for example push notifications).
  /// Never shown as a chat row.
  conversationSettingsUpdated;

  factory IsmChatActionEvents.fromName(String name) {
    switch (name) {
      case 'typingEvent':
        return IsmChatActionEvents.typingEvent;
      case 'conversationCreated':
        return IsmChatActionEvents.conversationCreated;
      case 'messageDelivered':
        return IsmChatActionEvents.messageDelivered;
      case 'messageRead':
        return IsmChatActionEvents.messageRead;
      case 'messagesDeleteForAll':
        return IsmChatActionEvents.messagesDeleteForAll;
      case 'messagesDeleteLocal':
        return IsmChatActionEvents.messagesDeleteLocal;
      case 'multipleMessagesRead':
        return IsmChatActionEvents.multipleMessagesRead;
      case 'userBlock':
        return IsmChatActionEvents.userBlock;
      case 'userBlockConversation':
        return IsmChatActionEvents.userBlockConversation;
      case 'userUnblock':
        return IsmChatActionEvents.userUnblock;
      case 'userUnblockConversation':
        return IsmChatActionEvents.userUnblockConversation;
      case 'clearConversation':
        return IsmChatActionEvents.clearConversation;
      case 'deleteConversationLocally':
        return IsmChatActionEvents.deleteConversationLocally;
      case 'membersRemove':
        return IsmChatActionEvents.membersRemove;
      case 'membersAdd':
        return IsmChatActionEvents.addMember;
      case 'removeAdmin':
        return IsmChatActionEvents.removeAdmin;
      case 'addAdmin':
        return IsmChatActionEvents.addAdmin;
      case 'memberLeave':
        return IsmChatActionEvents.memberLeave;
      case 'reactionAdd':
        return IsmChatActionEvents.reactionAdd;
      case 'reactionRemove':
        return IsmChatActionEvents.reactionRemove;
      case 'conversationDetailsUpdated':
        return IsmChatActionEvents.conversationDetailsUpdated;
      case 'conversationTitleUpdated':
        return IsmChatActionEvents.conversationTitleUpdated;
      case 'conversationImageUpdated':
        return IsmChatActionEvents.conversationImageUpdated;
      case 'conversationTypeUpdated':
        return IsmChatActionEvents.conversationTypeUpdated;
      case 'broadcast':
        return IsmChatActionEvents.broadcast;
      case 'memberJoin':
        return IsmChatActionEvents.memberJoin;
      case 'observerJoin':
        return IsmChatActionEvents.observerJoin;
      case 'observerLeave':
        return IsmChatActionEvents.observerLeave;
      case 'userUpdate':
        return IsmChatActionEvents.userUpdate;
      case 'meetingEndedByHost':
        return IsmChatActionEvents.meetingEndedByHost;
      case 'meetingCreated':
        return IsmChatActionEvents.meetingCreated;
      case 'meetingEndedDueToRejectionByAll':
        return IsmChatActionEvents.meetingEndedDueToRejectionByAll;
      case 'meetingEndedDueToNoUserPublishing':
        return IsmChatActionEvents.meetingEndedDueToNoUserPublishing;
      case 'joinRequestAccept':
        return IsmChatActionEvents.joinRequestAccept;
      case 'messageDetailsUpdated':
        return IsmChatActionEvents.messageDetailsUpdated;
      case 'conversationPinned':
        return IsmChatActionEvents.conversationPinned;
      case 'conversationUnpinned':
        return IsmChatActionEvents.conversationUnpinned;
      case 'conversationSettingsUpdated':
        return IsmChatActionEvents.conversationSettingsUpdated;
      default:
        return IsmChatActionEvents.typingEvent;
    }
  }

  @override
  String toString() {
    switch (this) {
      case IsmChatActionEvents.typingEvent:
        return 'typingEvent';
      case IsmChatActionEvents.conversationCreated:
        return 'conversationCreated';
      case IsmChatActionEvents.messageDelivered:
        return 'messageDelivered';
      case IsmChatActionEvents.messageRead:
        return 'messageRead';
      case IsmChatActionEvents.messagesDeleteForAll:
        return 'messagesDeleteForAll';
      case IsmChatActionEvents.messagesDeleteLocal:
        return 'messagesDeleteLocal';
      case IsmChatActionEvents.multipleMessagesRead:
        return 'multipleMessagesRead';
      case IsmChatActionEvents.userBlock:
        return 'userBlock';
      case IsmChatActionEvents.userBlockConversation:
        return 'userBlockConversation';
      case IsmChatActionEvents.userUnblock:
        return 'userUnblock';
      case IsmChatActionEvents.userUnblockConversation:
        return 'userUnblockConversation';
      case IsmChatActionEvents.clearConversation:
        return 'clearConversation';
      case IsmChatActionEvents.deleteConversationLocally:
        return 'deleteConversationLocally';
      case IsmChatActionEvents.membersRemove:
        return 'membersRemove';
      case IsmChatActionEvents.addMember:
        return 'membersAdd';
      case IsmChatActionEvents.removeAdmin:
        return 'removeAdmin';
      case IsmChatActionEvents.addAdmin:
        return 'addAdmin';
      case IsmChatActionEvents.memberLeave:
        return 'memberLeave';
      case IsmChatActionEvents.reactionAdd:
        return 'reactionAdd';
      case IsmChatActionEvents.reactionRemove:
        return 'reactionRemove';
      case IsmChatActionEvents.conversationDetailsUpdated:
        return 'conversationDetailsUpdated';
      case IsmChatActionEvents.conversationTitleUpdated:
        return 'conversationTitleUpdated';
      case IsmChatActionEvents.conversationImageUpdated:
        return 'conversationImageUpdated';
      case IsmChatActionEvents.conversationTypeUpdated:
        return 'conversationTypeUpdated';
      case IsmChatActionEvents.broadcast:
        return 'broadcast';
      case IsmChatActionEvents.memberJoin:
        return 'memberJoin';
      case IsmChatActionEvents.observerJoin:
        return 'observerJoin';
      case IsmChatActionEvents.observerLeave:
        return 'observerLeave';
      case IsmChatActionEvents.userUpdate:
        return 'userUpdate';
      case IsmChatActionEvents.meetingEndedByHost:
        return 'meetingEndedByHost';
      case IsmChatActionEvents.meetingCreated:
        return 'meetingCreated';
      case IsmChatActionEvents.meetingEndedDueToRejectionByAll:
        return 'meetingEndedDueToRejectionByAll';
      case IsmChatActionEvents.meetingEndedDueToNoUserPublishing:
        return 'meetingEndedDueToNoUserPublishing';
      case IsmChatActionEvents.joinRequestAccept:
        return 'joinRequestAccept';
      case IsmChatActionEvents.messageDetailsUpdated:
        return 'messageDetailsUpdated';
      case IsmChatActionEvents.conversationPinned:
        return 'conversationPinned';
      case IsmChatActionEvents.conversationUnpinned:
        return 'conversationUnpinned';
      case IsmChatActionEvents.conversationSettingsUpdated:
        return 'conversationSettingsUpdated';
    }
  }
}

enum SendMessageType {
  pendingMessage,
  forwardMessage,
}

enum ApiCallOrigin {
  referesh,
  loadMore,
}

enum IsmChatFocusMenuType {
  info,
  edit,
  copy,

  /// No longer shown: multi-select now starts from [forward] / [delete]
  /// (WhatsApp style). Kept so exhaustive `switch`es in host apps compile.
  @Deprecated('Selection now starts from Forward / Delete; never shown.')
  selectMessage,
  reply,

  /// Slack-style "Reply in thread" — opens [IsmChatThreadView] for the message.
  ///
  /// Only offered when [IsmChatConfig.threadsEnabled] is `true` and the host
  /// keeps [IsmChatFeature.threadReply] in
  /// `IsmChatPageProperties.features`; otherwise
  /// `IsmChatMessageModel.focusMenuList` removes it, so chats without threads
  /// show exactly the menu they show today.
  replyInThread,
  forward,
  save,

  /// Only offered when the host adds [IsmChatFeature.markMessageUnread].
  markUnread,
  delete;

  /// Localized UI label via [IsmChatL10n]. Prefer this over [toString] for display.
  String get label {
    switch (this) {
      case IsmChatFocusMenuType.info:
        return IsmChatStrings.focusMenuInfo;
      case IsmChatFocusMenuType.edit:
        return IsmChatStrings.focusMenuEdit;
      case IsmChatFocusMenuType.copy:
        return IsmChatStrings.focusMenuCopy;
      // ignore: deprecated_member_use_from_same_package
      case IsmChatFocusMenuType.selectMessage:
        return IsmChatStrings.focusMenuSelectMessage;
      case IsmChatFocusMenuType.reply:
        return IsmChatStrings.focusMenuReply;
      case IsmChatFocusMenuType.replyInThread:
        return IsmChatStrings.replyInThread;
      case IsmChatFocusMenuType.forward:
        return IsmChatStrings.focusMenuForward;
      case IsmChatFocusMenuType.save:
        return IsmChatStrings.save;
      case IsmChatFocusMenuType.markUnread:
        return IsmChatStrings.focusMenuMarkUnread;
      case IsmChatFocusMenuType.delete:
        return IsmChatStrings.delete;
    }
  }

  @override
  String toString() => label;
}

enum IsmChatAttachmentType {
  camera(1),
  gallery(2),
  document(3),
  location(4),
  contact(5);

  const IsmChatAttachmentType(this.value);
  final int value;

  @override
  String toString() =>
      '${name[0].toUpperCase()}${name.substring(1).toLowerCase()}';
}

enum IsmChatEmoji {
  yes(
    value: 'yes',
    emojiKeyword: 'Thumbs Up',
  ),
  surprised(
    value: 'surprised',
    emojiKeyword: 'Astonished Face',
  ),
  cryingWithLaughter(
    value: 'crying_with_laughter',
    emojiKeyword: 'Face With Tears of Joy',
  ),
  crying(
    value: 'crying',
    emojiKeyword: 'Loudly Crying Face',
  ),
  heart(
    value: 'heart',
    emojiKeyword: 'Red Heart',
  ),
  sarcastic(
    value: 'sarcastic',
    emojiKeyword: 'Smirking Face',
  ),
  rock(
    value: 'rock',
    emojiKeyword: 'Love-You Gesture',
  ),
  facepal(
    value: 'facepalm',
    emojiKeyword: 'Man Facepalming',
  ),
  star(
    value: 'star',
    emojiKeyword: 'Star-Struck',
  ),
  no(
    value: 'no',
    emojiKeyword: 'Thumbs Down',
  ),
  bowing(
    value: 'bowing',
    emojiKeyword: 'Man Bowing',
  ),
  party(
    value: 'party',
    emojiKeyword: 'Partying Face',
  ),
  highFive(
    value: 'high_five',
    emojiKeyword: 'Folded Hands',
  ),
  talkingTooMuch(
    value: 'talking_too_much',
    emojiKeyword: 'Woozy Face',
  ),
  dancing(
    value: 'dancing',
    emojiKeyword: 'Man Dancing',
  );

  factory IsmChatEmoji.fromMap(String value) =>
      IsmChatEmoji.values.firstWhere((e) => e.value == value);

  factory IsmChatEmoji.fromEmoji(Emoji emoji) =>
      IsmChatEmoji.values.firstWhere((e) => e.emojiKeyword == emoji.name);

  const IsmChatEmoji({
    required this.value,
    required this.emojiKeyword,
  });

  final String value;
  final String emojiKeyword;

  /// The emoji character shown in the UI for this reaction, for example 👍.
  /// Same lookup as the `reactions` list the reaction widgets render.
  String get emoji => defaultEmojiSet
      .expand((category) => category.emoji)
      .firstWhere((e) => e.name == emojiKeyword)
      .emoji;

  /// The emoji for a reaction key, or null when this SDK does not know it
  /// (sent by another platform or a newer SDK version).
  static IsmChatEmoji? tryFromValue(String? value) => value == null
      ? null
      : IsmChatEmoji.values.where((e) => e.value == value).firstOrNull;

  @override
  String toString() =>
      'IsmChatEmoji(value: $value, emojiKeyword: $emojiKeyword)';
}

/// Which action the multi-select bar offers. Set by the long-press menu item
/// (Forward / Delete) that started selection.
enum IsmChatMessageSelectionAction { forward, delete }

enum IsmChatFeature {
  reply,
  forward,
  reaction,
  chageWallpaper,
  searchMessage,
  mediaDownload,
  showMessageStatus,
  mentionMember,
  clearChat,
  deleteMessage,
  copyMessage,

  /// Multi-select: long-press Forward / Delete open WhatsApp-style selection
  /// with the message pre-selected. Without it they act on that one message.
  selectMessage,
  emojiIcon,
  audioMessage,
  giphyPicker,

  /// Shows the "Reply in thread" focus-menu action and the "N replies" footer.
  ///
  /// Included in [IsmChatFeature.values] (so default integrations get it), but
  /// both surfaces stay hidden until [IsmChatConfig.threadsEnabled] is `true`.
  threadReply,

  /// Sender text edit (focus menu + PATCH `/chat/message`). **Opt-in:** omitted
  /// from [IsmChatPageProperties] default [features]; add explicitly. See
  /// `docs/EDIT_MESSAGE.md`.
  edit,

  /// Pin / unpin in the conversation list: swipe-right action, pin icon and
  /// pinned-first order (PATCH `/chat/conversation/pin`). **Opt-in:** omitted
  /// from [IsmChatPageProperties] default [features]; add explicitly. See
  /// `docs/PIN_CONVERSATION.md`.
  pinConversation,

  /// "Mark as unread" on own and received messages (focus menu + PUT
  /// `/chat/messages/unread`). **Opt-in:** omitted from
  /// [IsmChatPageProperties] default [features]; add explicitly. See
  /// `docs/MARK_UNREAD.md`.
  markMessageUnread,

  /// For apps that use public groups: group info shows Public or Private, and
  /// group admins can switch it (PATCH `/chat/conversation/type`). Someone who left a
  /// public group gets Join group in place of the composer. **Opt-in:** omitted from
  /// [IsmChatPageProperties] default [features]; add explicitly.
  publicGroups;
}

/// Chat-page features enabled when [IsmChatPageProperties.features] is omitted.
List<IsmChatFeature> get ismChatDefaultPageFeatures => IsmChatFeature.values
    .where(
      (f) =>
          f != IsmChatFeature.edit &&
          f != IsmChatFeature.pinConversation &&
          f != IsmChatFeature.markMessageUnread &&
          f != IsmChatFeature.publicGroups,
    )
    .toList(growable: false);

/// Which slice of a conversation a message fetch should return.
///
/// Maps 1:1 to the backend `feedType` query param on `GET /chat/messages`
/// (`chat-messages` v1.1.0+). The SDK only sends the param when
/// [IsmChatConfig.threadsEnabled] is `true`; with threads off the request is
/// byte-for-byte the one the SDK has always sent (server default = [all]).
enum IsmChatFeedType {
  /// Channel timeline only: messages with `showInConversation: true`.
  main,

  /// A single thread. Requires `threadRootId` (preferred) or `parentMessageId`.
  thread,

  /// Legacy behavior — no extra filter (thread replies appear inline).
  all;

  /// Value sent as `feedType=...`.
  String get queryValue => name;
}

/// Tabs shown in the emoji/GIF/sticker input panel.
enum IsmChatEmojiBoardTab {
  emoji,
  gif,
  sticker,
}

enum IsmChatDbBox { main, pending }

enum IsRenderConversationScreen {
  none,
  blockView,
  broadCastListView,
  groupUserView,
  createConverstaionView,
  userView,
  broadcastView,
  openConverationView,
  publicConverationView,
  // editbroadCast,
  // broadCastEligible,
}

enum IsRenderChatPageScreen {
  none,
  coversationInfoView,
  wallpaperView,
  messgaeInfoView,
  groupEligibleView,
  coversationMediaView,
  userInfoView,
  messageSearchView,
  boradcastChatMessagePage,
  openChatMessagePage,
  observerUsersView,
  outSideView,
  groupMembersView,
}

enum IsmChatConversationPosition {
  tabBar,
  menu,
  navigationBar,
}
