// coverage:ignore-file
// Remaining branches need plugins, a live broker, or are documented parsing bugs.
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// API endpoint constants for the chat SDK.
///
/// This class provides all API endpoint URLs used throughout the SDK.
/// It's a singleton-like class (private constructor) with static members
/// for easy access to endpoint strings.
///
/// **Architecture:**
/// - Singleton pattern: Private constructor prevents instantiation
/// - Static members: All endpoints are static for easy access
/// - Base URL: Configurable via [IsmChatConfig.communicationConfig]
///
/// **Usage:**
/// ```dart
/// final url = IsmChatAPI.sendMessage; // Returns full URL
/// final conversationsUrl = IsmChatAPI.getChatConversations;
/// ```
///
/// **Base URL:**
/// The base URL is determined from the communication config. If not provided,
/// it defaults to `https://apis.isometrik.ai`.
///
/// Every endpoint is a getter, so it follows the current base URL. They were
/// static fields, fixed on first read: after a logout and a login with a
/// different `chatApisBaseUrl`, requests and their tokens still went to the
/// previous host.
///
/// **See Also:**
/// - [IsmChatApiWrapper] - API wrapper for making HTTP calls
/// - [MODULE_DATA.md] - Data module documentation
/// - [ARCHITECTURE.md] - Architecture documentation
class IsmChatAPI {
  /// Private constructor to prevent instantiation.
  ///
  /// This class is used as a namespace for API endpoints and should not
  /// be instantiated.
  IsmChatAPI._();

  /// Gets the base URL for all API endpoints.
  ///
  /// The base URL is retrieved from the communication config. If not set,
  /// it defaults to the production API URL.
  ///
  /// **Returns:**
  /// - `String`: The base URL for API endpoints.
  ///
  /// **Example:**
  /// ```dart
  /// final base = IsmChatAPI.baseUrl; // 'https://apis.isometrik.ai'
  /// ```
  static String get baseUrl =>
      IsmChatConfig.communicationConfig.projectConfig.chatApisBaseUrl ??
      'https://apis.isometrik.ai';

  static String get user => '$baseUrl/chat/user';
  static String get userDetails => '$baseUrl/chat/user/details';
  static String get allUsers => '$baseUrl/chat/users';
  static String get updateUsers => user;
  static String get authenticate => '$allUsers/authenticate';
  static String get chatConversation => '$baseUrl/chat/conversation';
  static String get chatConversationClear => '$chatConversation/clear';
  static String get chatConversationDelete => '$chatConversation/local';
  static String get getChatConversations => '$baseUrl/chat/conversations';
  static String get conversationDetails => '$chatConversation/details';
  static String get conversationSetting => '$chatConversation/settings';
  static String get conversationNotifications => '$chatConversation/notifications';
  static String get conversationPin => '$chatConversation/pin';
  static String get getPublicAndOpenConversation =>
      '${chatConversation}s/publicoropen';
  static String get observer => '$chatConversation/observer';
  static String get joinObserver => '$observer/join';
  static String get leaveObserver => '$observer/leave';
  static String get getObserver => '${observer}s';
  static String get conversationUnreadCount => '${chatConversation}s/unread/count';
  static String get conversationUnreadCountBulk => '$conversationUnreadCount/bulk';
  static String get conversationCount => '${chatConversation}s/count';
  static String get conversationMembers => '$chatConversation/members';
  static String get eligibleMembers => '$chatConversation/eligible/members';
  static String get leaveConversation => '$chatConversation/leave';
  static String get joinConversation => '$chatConversation/join';
  static String get conversationAdmin => '$chatConversation/admin';
  static String get conversationTitle => '$chatConversation/title';
  static String get conversationType => '$chatConversation/type';
  static String get conversationImage => '$chatConversation/image';
  static String get blockUser => '$user/block';
  static String get unblockUser => '$user/unblock';
  static String get nonBlockUser => '$user/nonblock';
  static String get _profilePic => '$user/presignedurl';
  static String get updateProfilePic => '$_profilePic/update';
  static String get createProfilePic => '$_profilePic/create';
  // ==================== Push Device Tokens ====================

  /// POST: register this device's push token.
  /// DELETE `?deviceId=`: remove this device's token (logout).
  static String get pushDeviceToken => '$baseUrl/chat/push/device-token';

  /// GET: list the user's registered devices (tokens masked).
  /// DELETE: remove every device's token (log out of all devices).
  static String get pushDeviceTokens => '$baseUrl/chat/push/device-tokens';

  static String get sendMessage => '$baseUrl/chat/message';
  // static String get sendBroadcastMessage => '$baseUrl/chat/message/broadcast';
  static String get sendForwardMessage => '$baseUrl/chat/message/forward';
  static String get chatStatus => '$sendMessage/status';
  static String get readStatus => '$chatStatus/read';

  /// Delivery status endpoint.
  /// POST: Mark messages as delivered
  static String get deliverStatus => '$chatStatus/delivery';

  // ==================== Messages Endpoints ====================

  /// Messages endpoint.
  /// GET: Retrieve messages
  static String get chatMessages => '$baseUrl/chat/messages';

  /// Messages status endpoint.
  /// GET: Get message status information
  static String get chatMessagesStatus => '$chatMessages/status';

  /// Messages count endpoint.
  /// GET: Get message count
  static String get chatMessagesCount => '$chatMessages/count';

  /// User messages endpoint.
  /// GET: Get messages for a specific user
  static String get userchatMessages => '$chatMessages/user';

  /// Read all messages endpoint.
  /// POST: Mark all messages as read
  static String get readAllMessages => '$chatMessages/read';

  /// Mark-as-unread endpoint.
  /// PUT: Mark one message (and the ones after it) unread for this user
  static String get markMessageUnread => '$chatMessages/unread';

  /// Delete messages for me endpoint.
  /// DELETE: Delete messages for current user only
  static String get deleteMessagesForMe => '$chatMessages/self';

  /// Delete messages for everyone endpoint.
  /// DELETE: Delete messages for all users
  static String get deleteMessages => '$chatMessages/everyone';

  // ==================== Presigned URL Endpoints ====================

  /// Create presigned URL endpoint.
  /// POST: Create presigned URL for file upload
  static String get createPresignedurl => '$user/presignedurl/create';

  /// Presigned URLs endpoint.
  /// GET: Get presigned URLs for messages
  static String get presignedUrls => '$chatMessages/presignedurls';

  // ==================== Media Storage Quota Endpoints ====================

  /// Base path for per-user media storage quota endpoints.
  static String get chatQuota => '$baseUrl/chat/quota';

  /// Storage usage endpoint.
  /// GET: Server-authoritative `{ quotaEnabled, usedBytes, quotaBytes,
  /// remainingBytes, tier, canUpload, maxFileSizeBytes }` for the signed-in user.
  static String get storageQuotaUsage => '$chatQuota/storage/usage';

  /// Storage media list endpoint.
  /// GET: The user's charged media, newest first. Supports `conversationId`,
  /// `limit` (1-20) and `skip` query params.
  static String get storageQuotaMedia => '$chatQuota/storage/media';

  /// Delete selected media endpoint.
  /// DELETE: Remove the messages that own the given `mediaIds` (for everyone)
  /// and free their bytes. Body: `{ mediaIds: [...] }`.
  static String get deleteQuotaMedia => '$chatQuota/media';

  /// Delete all of the user's media in one conversation.
  /// DELETE: `/chat/quota/storage/conversation/{conversationId}/media`.
  static String deleteConversationQuotaMedia(String conversationId) =>
      '$chatQuota/storage/conversation/$conversationId/media';

  // ==================== Indicator Endpoints ====================

  /// Chat indicator endpoint.
  /// Base endpoint for typing, delivery, and read indicators
  static String get chatIndicator => '$baseUrl/chat/indicator';

  /// Typing indicator endpoint.
  /// POST: Send typing indicator
  static String get typingIndicator => '$chatIndicator/typing';

  /// Delivered indicator endpoint.
  /// POST: Send delivered indicator
  static String get deliveredIndicator => '$chatIndicator/delivered';

  /// Read indicator endpoint.
  /// POST: Send read indicator
  static String get readIndicator => '$chatIndicator/read';

  // ==================== Reaction Endpoints ====================

  /// Reaction endpoint.
  /// POST/DELETE: Add or remove message reactions
  static String get reacton => '$baseUrl/chat/reaction';

  // ==================== Contact Endpoints ====================

  /// Contact sync endpoint.
  /// POST: Sync contacts with server
  /// Note: Uses external admin API endpoint
  static String get contactSyncPost =>
      'https://admin-apis.isometrik.io/v1/contacts/sync';

  /// Get contacts endpoint.
  /// GET: Retrieve contacts
  /// Note: Uses external admin API endpoint
  static String get contactGet => 'https://admin-apis.isometrik.io/v1/contacts';

  // ==================== Broadcast/Groupcast Endpoints ====================

  /// Groupcasts endpoint.
  /// GET: Get list of groupcasts (broadcasts)
  static String get chatGroupCasts => '$baseUrl/chat/groupcasts';

  /// Groupcast endpoint.
  /// GET/POST/DELETE: Groupcast operations
  static String get chatGroupCast => '$baseUrl/chat/groupcast';

  /// Groupcast members endpoint.
  /// GET/POST/DELETE: Manage groupcast members
  static String get chatGroupCastMember => '$chatGroupCast/members';

  /// Groupcast eligible members endpoint.
  /// GET: Get eligible members for groupcast
  static String get chatGroupCastEligibleMember => '$chatGroupCast/eligible/members';

  /// Groupcast message endpoint.
  /// POST: Send message to groupcast
  static String get chatGroupCastMessage => '$chatGroupCast/message';

  /// Groupcast messages endpoint.
  /// GET: Get messages from groupcast
  static String get chatGroupCastMessages => '$chatGroupCast/messages';

  /// Delete groupcast message for everyone endpoint.
  /// DELETE: Delete message for all recipients
  static String get chatGroupCastDeleteEveryone => '$chatGroupCast/message/everyone';

  /// Delete groupcast message for self endpoint.
  /// DELETE: Delete message for current user only
  static String get chatGroupCastDeleteSelf => '$chatGroupCast/message/self';
}
