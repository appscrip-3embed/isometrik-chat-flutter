// coverage:ignore-file
// Remaining branches need plugins, a live broker, or are documented parsing bugs.
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

class IsmChatConfig {
  const IsmChatConfig._();
  static late IsmChatCommunicationConfig communicationConfig;
  static late GlobalKey<NavigatorState> kNavigatorKey;
  static late BuildContext context;
  static bool configInitilized = false;

  /// Navigator context, falling back to [context] when a chat host has set it.
  ///
  /// Returns `null` in headless unit tests where neither is available — prefer
  /// this over `kNavigatorKey.currentContext ?? context`, which throws if
  /// [context] was never assigned.
  ///
  /// **Reuse:** any controller/utility that only needs an optional BuildContext
  /// (keyboard insets, hide-keyboard side effects, etc.) should call this.
  static BuildContext? get contextOrNull {
    try {
      // kNavigatorKey is `late` too: reading it before initialize threw.
      final navContext = kNavigatorKey.currentContext;
      if (navContext != null) return navContext;
    } catch (_) {}
    try {
      return context;
    } catch (_) {
      return null;
    }
  }
  static IsmChatThemeData? _chatLightTheme;
  static IsmChatThemeData? _chatDarkTheme;
  static IsmChatDBWrapper? dbWrapper;

  static bool useDatabase = false;
  static bool shouldPendingMessageSend = true;
  static bool shouldSetupMqtt = true;
  static String dbName = IsmChatStrings.dbname;
  static Duration animationDuration = const Duration(milliseconds: 300);
  static NotificaitonCallback? showNotification;
  static ConnectionStateCallback? mqttConnectionStatus;
  static SortingConversationCallback? sortConversationWithIdentifier;

  /// Optional timezone offset for all chat dates/times.
  ///
  /// - If `null` (default), the SDK uses the device's local timezone.
  /// - If set, all date/time formatting helpers will convert timestamps using
  ///   this offset (assuming timestamps are in UTC or server time).
  ///
  /// This is useful when you want to display times according to a specific
  /// region (e.g., the server or tenant region) instead of the device timezone.
  ///
  /// **Note:** For per-user timezone support, use [userTimeZoneOffset] callback instead.
  ///
  /// Example (IST, UTC+5:30):
  /// ```dart
  /// IsmChatConfig.timeZoneOffset = const Duration(hours: 5, minutes: 30);
  /// ```
  static Duration? timeZoneOffset;

  /// Callback to get timezone offset for a specific user.
  ///
  /// This allows displaying timestamps according to the user's timezone,
  /// which is especially useful for agent/admin interfaces where you want to
  /// show times as the user sees them, not as the agent sees them.
  ///
  /// **Parameters:**
  /// - `userId`: The user ID to get timezone for
  /// - `conversationId`: Optional conversation ID for context
  ///
  /// **Returns:**
  /// - `Duration?`: Timezone offset from UTC (e.g., `Duration(hours: -5)` for EST)
  /// - `null`: Falls back to [timeZoneOffset] or device timezone
  ///
  /// **Example:**
  /// ```dart
  /// IsmChatConfig.userTimeZoneOffset = (userId, conversationId) {
  ///   // Get user's timezone from your user database
  ///   if (userId == 'user123') {
  ///     return const Duration(hours: -5); // EST
  ///   }
  ///   return null; // Use default
  /// };
  /// ```
  ///
  /// **Use Case:**
  /// - Agent in Europe viewing chat with user in USA
  /// - Agent should see "9 AM" (user's time) not "3:33 PM" (agent's time)
  /// - This prevents confusion when agent says "you let me wait since morning"
  static Duration? Function(String userId, String? conversationId)?
      userTimeZoneOffset;
  // static bool isShowMqttConnectErrorDailog = false;

  /// This callback is to be used if you want to make certain changes while conversation data is being parsed from the API
  static ConversationParser? conversationParser;

  /// Host app brightness for chat UI. Set on every chat open / theme change when
  /// the app uses [MaterialApp] (not [GetMaterialApp]) — [Get.isDarkMode] stays false.
  ///
  /// ```dart
  /// IsmChatConfig.chatBrightness = Theme.of(context).brightness;
  /// // or: IsmChatConfig.syncChatBrightness(Theme.of(context).brightness);
  /// ```
  static Brightness? get chatBrightness => _chatBrightness;

  static set chatBrightness(Brightness? value) => _chatBrightness = value;

  static Brightness? _chatBrightness;

  /// Host brightness sync when using MaterialApp (see [chatBrightness]).
  static void syncChatBrightness(Brightness brightness) {
    _chatBrightness = brightness;
  }

  /// True when chat should use [chatDarkTheme]. Prefers [chatBrightness], then [Get.isDarkMode].
  static bool get isChatDarkMode {
    final brightness = _chatBrightness;
    if (brightness != null) {
      return brightness == Brightness.dark;
    }
    return Get.isDarkMode;
  }

  static IsmChatThemeData get chatTheme => isChatDarkMode
      ? _chatDarkTheme ?? IsmChatThemeData.dark()
      : _chatLightTheme ?? IsmChatThemeData.light();

  // ignore: avoid_setters_without_getters
  static set chatLightTheme(IsmChatThemeData data) => _chatLightTheme = data;

  // ignore: avoid_setters_without_getters
  static set chatDarkTheme(IsmChatThemeData data) => _chatDarkTheme = data;
  static String? fontFamily;
  static String? notificationIconPath;
  static SendMessageCallback? sendPaidWalletMessage;
  static IsmPaidWalletConfig? paidWalletModel;
  static ResponseCallback? paidWalletMessageApiResponse;
  static ResponseCallback? chatInvalidate;

  /// Error and analytics events (API results, repository failures, MQTT
  /// connection problems, media failures), e.g. for Sentry.
  ///
  /// Events never contain headers, request or response bodies, message text,
  /// media URLs or raw user ids, and exceptions are passed as a sanitized
  /// [IsmChatSdkException]. Successful API calls are emitted with
  /// `isError: false`; use those as breadcrumbs only.
  ///
  /// Called synchronously on the SDK's code path, so keep it cheap. Errors
  /// thrown by the callback are caught. See `docs/ANALYTICS_EVENTS.md`.
  static IsmChatEventCallback? onEvent;

  /// Optional HTTP client for all chat REST calls (e.g. one with
  /// certificate pinning or an instrumented client). The SDK never closes
  /// it. When `null`, a short-lived client is created per request.
  static http.Client? httpClient;
  static bool? isMonthFirst;
  static ConversationVoidCallback? onConversationCreated;
  static bool? messageEncrypted;

  /// When `true`, outgoing text is masked in local UI/DB (email, phone, social
  /// URLs) while the **original** body is still sent to the backend.
  ///
  /// Default / unset = off — existing projects keep current behavior.
  /// Enable only for apps that need this privacy rule:
  /// ```dart
  /// await IsmChat.i.initialize(
  ///   maskSensitiveContent: true,
  ///   // ...
  /// );
  /// ```
  /// See [IsmChatSensitiveContentMasker] for formats and pending-retry handling.
  static bool maskSensitiveContent = false;

  static NotificationBodyCallback? notificationBody;

  /// Master switch for Slack-style message **threads**.
  ///
  /// Default `false` — every existing integration keeps the current chat
  /// experience exactly as it is (replies stay inline in the timeline, no
  /// thread panel, no `feedType` query param on message fetches).
  ///
  /// When `true` the SDK switches to the threaded model:
  /// - the channel timeline is fetched with `feedType=main`, so thread-only
  ///   replies no longer appear inline,
  /// - root messages show a tappable "N replies" footer
  ///   ([IsmChatThreadFooter]) built from `replyCount`,
  /// - the focus menu gains "Reply in thread", which opens [IsmChatThreadView],
  /// - thread replies are sent with `messageType: 4`, `parentMessageId` and
  ///   `showInConversation: false` (or `true` for "also send to channel"),
  /// - incoming thread replies are routed to the open thread instead of the
  ///   channel list ([IsmChatThreadCoordinator]).
  ///
  /// Requires backend `chat-messages` v1.1.0+ (`threadRootId` / `replyCount` /
  /// `feedType`). Set it at init or flip it at runtime:
  /// ```dart
  /// await IsmChat.i.initialize(threadsEnabled: true, /* ... */);
  /// // or later, e.g. from a settings switch:
  /// IsmChat.i.setThreadsEnabled(true);
  /// ```
  /// See `docs/THREADS.md`.
  static bool threadsEnabled = false;
}

class IsmPaidWalletConfig {
  IsmPaidWalletConfig({
    required this.apiUrl,
    required this.authToken,
    this.customType,
  });
  final String apiUrl;
  final String authToken;
  final Future<Map<String, dynamic>> Function(
    IsmChatConversationModel?,
  )? customType;
}
