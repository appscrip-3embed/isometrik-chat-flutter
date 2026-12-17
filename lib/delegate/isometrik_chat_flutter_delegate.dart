part of '../isometrik_chat_flutter.dart';

/// Main delegate class for IsmChat SDK.
///
/// This class uses mixins to organize functionality into focused modules:
/// - [IsmChatDelegateInitializationMixin]: SDK initialization and MQTT setup
/// - [IsmChatDelegateMqttMixin]: MQTT event handling and topic management
/// - [IsmChatDelegateUiMixin]: UI state management and view updates
/// - [IsmChatDelegateConversationMixin]: Conversation CRUD operations
/// - [IsmChatDelegateUserMixin]: User management (block/unblock, activity)
/// - [IsmChatDelegateMessageMixin]: Message operations
/// - [IsmChatDelegateCleanupMixin]: Database and resource cleanup
/// - [IsmChatDelegateNavigationMixin]: Navigation from outside chat context
/// - [IsmChatDelegateNotificationMixin]: Push notification handling
/// - [IsmChatDelegatePushMixin]: Push device-token registration
/// - [IsmChatDelegatePaidMediaMixin]: Paid media handling for external processing
/// - [IsmChatDelegateComposerMixin]: Host-app custom composer actions
/// - [IsmChatDelegateChatListMixin]: Host-app custom chat-list screen actions
/// - [IsmChatDelegateStorageMixin]: Per-user media storage quota surface
/// - [IsmChatDelegateThreadsMixin]: Slack-style message threads
class IsmChatDelegate
    with
        IsmChatDelegateInitializationMixin,
        IsmChatDelegateMqttMixin,
        IsmChatDelegateUiMixin,
        IsmChatDelegateConversationMixin,
        IsmChatDelegateUserMixin,
        IsmChatDelegateMessageMixin,
        IsmChatDelegateCleanupMixin,
        IsmChatDelegateNavigationMixin,
        IsmChatDelegateNotificationMixin,
        IsmChatDelegatePushMixin,
        IsmChatDelegatePaidMediaMixin,
        IsmChatDelegateComposerMixin,
        IsmChatDelegateChatListMixin,
        IsmChatDelegateStorageMixin,
        IsmChatDelegateThreadsMixin {
  IsmChatDelegate();

  // Configuration & State Management
  static IsmChatCommunicationConfig? _config;
  IsmChatCommunicationConfig? get config => _config;

  static IsmChatConfig? _ismChatConfig;
  IsmChatConfig? get ismChatConfig => _ismChatConfig;

  static final RxString _unReadConversationCount = ''.obs;
  String get unReadConversationCount => _unReadConversationCount.value;
  set unReadConversationCount(String value) =>
      _unReadConversationCount.value = value;

  static final Rx<String?> _chatPageTag = Rx<String?>(null);
  String? get chatPageTag => _chatPageTag.value;

  /// Skip no-ops and defer during build.
  ///
  /// [IsmChatPageView.initState] assigns this while the Navigator is still
  /// mounting the chat route. GetX notifies on the *first* write even when the
  /// value is unchanged (`firstRebuild`), which marks conversation-list [Obx]
  /// widgets dirty mid-build →
  /// `setState() or markNeedsBuild() called during build`.
  ///
  /// Same pattern as [IsmChatPageVariablesMixin.isMessagesLoading].
  set chatPageTag(String? value) {
    if (_chatPageTag.value == value) {
      // GetX would still notify on firstRebuild for an equal write — clear it.
      _chatPageTag.firstRebuild = false;
      return;
    }
    IsmChatUtility.notifyRxSafely(() {
      if (_chatPageTag.value == value) {
        _chatPageTag.firstRebuild = false;
        return;
      }
      _chatPageTag.value = value;
    });
  }

  static final Rx<String?> _chatListPageTag = Rx<String?>(null);
  String? get chatListPageTag => _chatListPageTag.value;

  /// Same build-safe Rx write rules as [chatPageTag].
  set chatListPageTag(String? value) {
    if (_chatListPageTag.value == value) {
      _chatListPageTag.firstRebuild = false;
      return;
    }
    IsmChatUtility.notifyRxSafely(() {
      if (_chatListPageTag.value == value) {
        _chatListPageTag.firstRebuild = false;
        return;
      }
      _chatListPageTag.value = value;
    });
  }
}
