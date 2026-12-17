import 'dart:async';

import 'package:elegant_notification/elegant_notification.dart';
import 'package:elegant_notification/resources/arrays.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter_example/main.dart';
import 'package:isometrik_chat_flutter_example/models/models.dart';
import 'package:isometrik_chat_flutter_example/res/res.dart';
import 'package:isometrik_chat_flutter_example/utilities/local_notice_service.dart';
import 'package:isometrik_chat_flutter_example/utilities/utilities.dart';
import 'package:package_info_plus/package_info_plus.dart';

class ChatListController extends GetxController {
  UserDetailsModel userDetails = UserDetailsModel();

  bool isBottomVisibile = true;

  final deviceConfig = Get.find<DeviceConfig>();

  /// Timer to update lastSeen every 30 seconds
  Timer? _lastActiveTimer;

  /// FCM token refreshes, forwarded to the SDK while logged in.
  StreamSubscription<String>? _tokenRefreshSub;

  @override
  void onInit() {
    super.onInit();
    userDetails = AppConfig.userDetail!;
    initialize();
  }

  @override
  void onClose() {
    _stopLastActiveTimer();
    _tokenRefreshSub?.cancel();
    super.onClose();
  }

  /// Stops the last active timer
  void _stopLastActiveTimer() {
    _lastActiveTimer?.cancel();
    _lastActiveTimer = null;
  }

  /// Checks if user is logged in and SDK is initialized
  bool _isUserLoggedIn() {
    try {
      // Check if SDK is initialized
      if (!IsmChatConfig.configInitilized) {
        return false;
      }

      // Check if user config exists and has valid userId
      final userId = IsmChatConfig.communicationConfig.userConfig.userId;
      if (userId.isEmpty) {
        return false;
      }

      return true;
    } catch (e) {
      // If any error occurs, assume user is not logged in
      return false;
    }
  }

  /// Prints every SDK event. Errors are marked ❌ and include the sanitized
  /// exception; successes (mostly `api_result`) are marked ✅.
  void _printChatEvent(IsmChatSdkEvent event) {
    if (!kDebugMode) return;
    final mark = event.isError ? '❌' : '✅';
    debugPrint('[ChatEvent] $mark ${event.toMap()}');
    if (event.isError && event.exception != null) {
      debugPrint('[ChatEvent]    exception: ${event.exception}');
    }
  }

  void initialize() async {
    IsmChatLog.error(AppConfig.userDetail?.toJson());
    await IsmChat.i.initialize(
      threadsEnabled: true,
      maskSensitiveContent: true,
      messageEncrypted: false,
      kNavigatorKey: kNavigatorKey,
      communicationConfig: IsmChatCommunicationConfig(
        userConfig: IsmChatUserConfig(
          userToken: AppConfig.userDetail?.userToken ?? '',
          userId: AppConfig.userDetail?.userId ?? '',
          userName: AppConfig.userDetail?.userName ?? '',
          userEmail: AppConfig.userDetail?.email ?? '',
          userProfile: '',
        ),
        mqttConfig: const IsmChatMqttConfig(
          hostName: kIsWeb
              ? Constants.hostnameForWeb
              : Constants.hostname, // Constants.hostname,
          port: kIsWeb ? Constants.portForWeb : Constants.port, // Constants.app
          useWebSocket: kIsWeb,
          websocketProtocols: [if (kIsWeb) 'mqtt'],
        ),
        projectConfig: IsmChatProjectConfig(
          accountId: Constants.accountId,
          appSecret: Constants.appSecret,
          userSecret: Constants.userSecret,
          keySetId: Constants.keysetId,
          licenseKey: Constants.licenseKey,
          projectId: Constants.projectId,
          deviceId: deviceConfig.deviceId ?? '',
        ),
      ),
      showNotification: (title, body, data) {
        if (IsmChatResponsive.isMobile(kNavigatorKey.currentContext!)) {
          // LocalNoticeService().showFlutterNotification(
          //   title,
          //   body,
          //   conversataionId: data['conversationId'] as String? ?? '',
          //   messageId: data['messageId']?.toString(),
          // );
        } else {
          ElegantNotification(
            icon: Icon(
              Icons.message_rounded,
              color: IsmChatConfig.chatTheme.primaryColor ?? Colors.blue,
            ),
            width: IsmChatDimens.twoHundredFifty,
            animation: AnimationType.fromRight,
            title: Text(title),
            description: Expanded(
              child: Text(
                body,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            progressIndicatorColor:
                IsmChatConfig.chatTheme.primaryColor ?? Colors.blue,
          ).show(kNavigatorKey.currentContext!);
        }
      },
      // SDK error/analytics events. A real app would forward these to
      // Sentry (see docs/ANALYTICS_EVENTS.md); the example just prints them.
      onEvent: _printChatEvent,
    );

    // Keep SDK UI language in sync with example config after SDK init.
    await AppConfig.applyLocale();

    // Chat pushes go to this device's registered FCM token
    // (docs/PUSH_NOTIFICATIONS.md).
    unawaited(_registerPushToken());

    // Start timer after successful initialization
    // _startLastActiveTimer();
  }

  /// Registers this device's FCM token with the chat backend and keeps it
  /// current. The example sets up Firebase on Android and iOS only.
  Future<void> _registerPushToken() async {
    if (kIsWeb) return;
    try {
      final messaging = FirebaseMessaging.instance;
      // iOS: FCM issues its token only after APNs has registered the device.
      // Always send the FCM token, never the APNs token.
      if (GetPlatform.isIOS && await _waitForApnsToken(messaging) == null) {
        IsmChatLog.error('Push: no APNs token yet; skipping registration');
        return;
      }
      final appVersion = (await PackageInfo.fromPlatform()).version;
      final token = await messaging.getToken();
      _printPushToken('FCM token', token);
      if (token != null) {
        await IsmChat.i.registerPushToken(token, appVersion: appVersion);
      }
      await _tokenRefreshSub?.cancel();
      _tokenRefreshSub = messaging.onTokenRefresh.listen((token) {
        _printPushToken('FCM token refreshed', token);
        IsmChat.i.registerPushToken(token, appVersion: appVersion);
      });
      // Installs from before device tokens were subscribed to a per-user
      // topic. Leave it, or those devices get every push twice.
      unawaited(
        messaging
            .unsubscribeFromTopic('chat-${userDetails.userId}')
            .catchError((_) {}),
      );
    } catch (e, st) {
      IsmChatLog.error('Push: registration failed: $e', st);
    }
  }

  /// Prints the whole token (debug builds only) so it can be copied into the
  /// Firebase console's "Send test message". The SDK's request logs mask it.
  void _printPushToken(String label, String? token) {
    if (!kDebugMode) return;
    debugPrint('[Push] $label (${token?.length ?? 0} chars): $token');
  }

  Future<String?> _waitForApnsToken(FirebaseMessaging messaging) async {
    for (var i = 0; i < 10; i++) {
      final apns = await messaging.getAPNSToken();
      if (apns != null) return apns;
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    return null;
  }

  void onSignOut() async {
    // Stop timer before logout
    _stopLastActiveTimer();
    // Token refreshes must not register this device for the next user.
    await _tokenRefreshSub?.cancel();
    _tokenRefreshSub = null;

    IsmChatUtility.showLoader();
    await dbWrapper?.deleteChatLocalDb();
    // Also removes this device's push token on the server.
    await IsmChat.i.logout();
    await _deletePushToken();
    IsmChatUtility.closeLoader();
    RouteManagement.offToLogin();
  }

  /// Kills this device's FCM token at Firebase. If logout's server DELETE
  /// failed (offline), the server's row now points at a dead token, so the
  /// next user on this device can't receive this user's pushes. The next
  /// login gets a fresh token.
  Future<void> _deletePushToken() async {
    if (kIsWeb) return;
    try {
      await FirebaseMessaging.instance.deleteToken().timeout(
        const Duration(seconds: 5),
      );
    } catch (e) {
      IsmChatLog.error('Push: deleting the FCM token failed: $e');
    }
  }

  /// "Log out of all devices": drops every device's push token, then logs
  /// out here. Other devices stop getting pushes at once.
  Future<void> onSignOutAllDevices() async {
    IsmChatUtility.showLoader();
    final ok = await IsmChat.i.unregisterAllPushTokens();
    IsmChatUtility.closeLoader();
    if (!ok) {
      IsmChatUtility.showToast('Could not log out other devices. Try again.');
      return;
    }
    onSignOut();
  }

  // void callFuncation() async {
  //   await Future.delayed(const Duration(seconds: 5));
  //   firstUpdateWidget = true;
  //   IsmChatApp.updateChatPageController();
  // }
}
