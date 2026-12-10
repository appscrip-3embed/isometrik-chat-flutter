part of '../isometrik_chat_flutter.dart';

/// Initialization mixin for IsmChatDelegate.
///
/// This mixin contains methods related to SDK initialization and MQTT setup.
/// All methods in this mixin are part of the IsmChatDelegate class.
mixin IsmChatDelegateInitializationMixin {
  /// Initializes the SDK with the provided configuration.
  ///
  /// Sets up all necessary components including database, MQTT connection,
  /// and configuration parameters.
  Future<void> initialize({
    required IsmChatCommunicationConfig communicationConfig,
    required GlobalKey<NavigatorState> kNavigatorKey,
    bool useDatabase = true,
    NotificaitonCallback? showNotification,
    String databaseName = IsmChatStrings.dbname,
    bool shouldPendingMessageSend = true,
    SendMessageCallback? sendPaidWalletMessage,
    IsmPaidWalletConfig? paidWalletConfig,
    ResponseCallback? paidWalletMessageApiResponse,
    SortingConversationCallback? sortConversationWithIdentifier,
    ConnectionStateCallback? mqttConnectionStatus,
    ResponseCallback? chatInvalidate,
    IsmChatEventCallback? onEvent,
    http.Client? httpClient,
    IsmMqttProperties? mqttProperties,
    bool? isMonthFirst,
    bool messageEncrypted = false,
    bool maskSensitiveContent = false,
    NotificationBodyCallback? notificationBody,
    bool threadsEnabled = false,
  }) async {
    final initTimer = IsmChatInitTimer(
      'SDK.initialize',
      context: communicationConfig.userConfig.userId,
    );
    IsmChatConfig.kNavigatorKey = kNavigatorKey;
    IsmChatConfig.messageEncrypted = messageEncrypted;
    IsmChatConfig.maskSensitiveContent = maskSensitiveContent;
    // Slack-style threads. Default false → the classic chat experience.
    IsmChatConfig.threadsEnabled = threadsEnabled;
    IsmChatConfig.notificationBody = notificationBody;
    IsmChatConfig.dbName = databaseName;
    IsmChatConfig.useDatabase = !kIsWeb && useDatabase;
    IsmChatConfig.communicationConfig = communicationConfig;
    IsmChatConfig.showNotification = showNotification;
    IsmChatConfig.mqttConnectionStatus = mqttConnectionStatus;
    IsmChatConfig.sortConversationWithIdentifier =
        sortConversationWithIdentifier;
    IsmChatConfig.shouldPendingMessageSend = shouldPendingMessageSend;
    IsmChatConfig.sendPaidWalletMessage = sendPaidWalletMessage;
    IsmChatConfig.paidWalletModel = paidWalletConfig;
    IsmChatConfig.paidWalletMessageApiResponse = paidWalletMessageApiResponse;
    IsmChatConfig.chatInvalidate = chatInvalidate;
    IsmChatConfig.onEvent = onEvent;
    IsmChatConfig.httpClient = httpClient;
    IsmChatConfig.isMonthFirst = isMonthFirst;
    IsmChatConfig.configInitilized = true;
    (this as IsmChatDelegate)._onChatSessionStarted();
    initTimer.checkpoint('config applied');

    // A new initialize (the next login) replaces the store. Close the old
    // one first: each open store keeps a background isolate and a database
    // connection alive.
    final previousDb = IsmChatConfig.dbWrapper;
    IsmChatConfig.dbWrapper = null;
    if (previousDb != null) {
      try {
        await previousDb.close();
      } catch (e, st) {
        IsmChatLog.error('Closing the previous local database failed: $e', st);
      }
    }
    try {
      IsmChatConfig.dbWrapper = await IsmChatDBWrapper.create();
      initTimer.checkpoint('local database ready');
    } catch (e, st) {
      // e.g. iOS background launch before first unlock (data protection),
      // low disk, or IndexedDB unavailable. Chat still works from the API;
      // every DB call is null-safe.
      IsmChatConfig.dbWrapper = null;
      IsmChatLog.error('Local chat database unavailable: $e', st);
      initTimer.checkpoint('local database unavailable');
    }

    // Safety: prevent local history leaking across accounts.
    //
    // The SDK stores conversations/messages locally under a shared DB name.
    // If an app logs out and logs in as another user without clearing the DB,
    // the next user can see the previous user's cached history.
    //
    // We store the last active userId in the user box. If it differs from the
    // current user, we clear the local chat DB before continuing.
    final currentUserId = communicationConfig.userConfig.userId.trim();
    if (currentUserId.isNotEmpty) {
      final lastUserId = (await IsmChatConfig.dbWrapper?.userDetailsBox.get(
        IsmChatStrings.activeUserIdKey,
      ))
          ?.toString()
          .trim();

      if (lastUserId != null &&
          lastUserId.isNotEmpty &&
          lastUserId != currentUserId) {
        await IsmChatConfig.dbWrapper?.deleteChatLocalDb();
        initTimer.checkpoint('cleared DB for new user');
      }
      await IsmChatConfig.dbWrapper?.userDetailsBox.put(
        IsmChatStrings.activeUserIdKey,
        currentUserId,
      );
    }
    initTimer.checkpoint('user session validated');

    await _initializeMqtt(
      config: communicationConfig,
      mqttProperties: mqttProperties ?? IsmMqttProperties(),
      initTimer: initTimer,
    );
    initTimer.finish('SDK ready');
    // A notification tapped before initialize() (cold start).
    (this as IsmChatDelegate)._replayQueuedNotification();
  }

  /// Initializes the MQTT connection with the provided configuration.
  ///
  /// Sets up the MQTT controller and establishes the connection.
  Future<void> _initializeMqtt({
    required IsmChatCommunicationConfig config,
    required IsmMqttProperties mqttProperties,
    IsmChatInitTimer? initTimer,
  }) async {
    if (!Get.isRegistered<IsmChatMqttController>()) {
      IsmChatMqttBinding().dependencies();
      initTimer?.checkpoint('mqtt controller registered');
    }
    IsmChatConfig.shouldSetupMqtt = mqttProperties.shouldSetupMqtt;
    // setup() assigns the MQTT/user/project config synchronously before its
    // first await, so deferring it is safe for callers that use the controller
    // right after initialize() returns.
    final setup = Get.find<IsmChatMqttController>().setup(
      config: config,
      mqttProperties: mqttProperties,
    );
    if (mqttProperties.awaitSetup) {
      await setup;
      initTimer?.checkpoint('mqtt setup complete');
      return;
    }
    initTimer?.checkpoint('mqtt setup deferred');
    unawaited(
      setup.catchError((Object e, StackTrace st) {
        IsmChatLog.error('Deferred MQTT setup failed: $e', st);
      }),
    );
  }
}
