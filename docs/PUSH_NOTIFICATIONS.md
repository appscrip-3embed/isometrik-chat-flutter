# Push notifications: device tokens

Chat push notifications go to the **FCM token registered for each of the
user's devices**. The SDK no longer uses an FCM topic, so you don't
subscribe to `chat-<userId>` any more.

The work is split like this:

| When | Who does it | Call |
|---|---|---|
| After login (every app start, after `initialize`) | Your app | `IsmChat.i.registerPushToken(token, appVersion: …)` |
| FCM token refresh | Your app | `IsmChat.i.registerPushToken(token, appVersion: …)` |
| Logout on this device | **SDK, automatically** | `IsmChat.i.logout()` |
| "Log out of all devices" | Your app | `IsmChat.i.unregisterAllPushTokens()`, then `logout()` |
| Devices list in settings | Your app | `IsmChat.i.getPushDevices()` |
| Turn chat pushes off but stay logged in | Your app | `IsmChat.i.unregisterPushToken()` |

The SDK makes the HTTP calls. It adds the auth headers, the platform, the
`deviceId` and the SDK version. Your app only supplies the FCM token and its
own version.

---

## 1. Before you start

- **Firebase Cloud Messaging** is set up in your app (`firebase_core`,
  `firebase_messaging`), with notification permission requested.
- **`deviceId`**: the value you pass in `IsmChatProjectConfig.deviceId` must be:
  - **stable**: the same on every launch of this install, and
  - **unique**: different on every phone and every browser.

  The backend keeps one token per `deviceId`. Two devices that share an id
  overwrite each other's token, and logging out on one removes the other's.
  Good sources are `AndroidDeviceInfo.id` and `IosDeviceInfo.identifierForVendor`.
  On web, use a random id that you create once and save in local storage
  (don't derive it from the browser's user agent).
- **App version**: for example from `package_info_plus`:
  `(await PackageInfo.fromPlatform()).version`.

> **iOS: send the FCM token, not the APNs token.** The backend sends through
> FCM. `FirebaseMessaging.instance.getToken()` returns the FCM token. The
> SDK rejects a 64-character hex APNs device token and logs an error.

---

## 2. Register after login and on token refresh

Call this after `IsmChat.i.initialize(...)` on every app start, not only on the
first login. The SDK sends nothing when the token hasn't changed during the
session, so calling it often costs nothing.

```dart
import 'dart:async';
import 'dart:io' show Platform;

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:package_info_plus/package_info_plus.dart';

StreamSubscription<String>? _tokenRefreshSub;

Future<void> registerChatPush() async {
  final messaging = FirebaseMessaging.instance;

  // iOS: FCM gives a token only after APNs has registered the device.
  if (!kIsWeb && Platform.isIOS) {
    String? apns;
    for (var i = 0; i < 10 && apns == null; i++) {
      apns = await messaging.getAPNSToken();
      if (apns == null) await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    if (apns == null) return; // Try again on the next app start.
  }

  final appVersion = (await PackageInfo.fromPlatform()).version;

  final token = await messaging.getToken(
    // Web only: your Web Push certificate key from the Firebase console.
    vapidKey: kIsWeb ? 'YOUR_VAPID_KEY' : null,
  );
  if (token != null) {
    await IsmChat.i.registerPushToken(token, appVersion: appVersion);
  }

  await _tokenRefreshSub?.cancel();
  _tokenRefreshSub = messaging.onTokenRefresh.listen(
    (token) => IsmChat.i.registerPushToken(token, appVersion: appVersion),
  );
}
```

```dart
await IsmChat.i.initialize(
  communicationConfig: config, // with a stable, unique deviceId
  kNavigatorKey: navigatorKey,
);
unawaited(registerChatPush());
```

`registerPushToken` returns `true` when the server holds the token. It
returns `false` without sending anything when:

- `initialize` hasn't run, or the user has logged out
- the token is empty, or it is an APNs token
- `deviceId` is empty
- the platform isn't Android, iOS or web

Each of these cases logs the reason. A network or server failure also
returns `false`, and the next call tries again.

---

## 3. Logout

```dart
await _tokenRefreshSub?.cancel(); // So a refresh can't register for the next user.
_tokenRefreshSub = null;
await IsmChat.i.logout();
```

`logout()` first removes this device's token
(`DELETE /chat/push/device-token?deviceId=…`). That step:

- waits for any registration still in flight, so the server ends with no token
- takes at most **5 seconds**, and never makes the logout fail (offline logout
  still works)
- runs before the user token is cleared

If your app must remove the token itself, call
`IsmChat.i.unregisterPushToken()` and then `IsmChat.i.logout(unregisterPushToken: false)`.
Most apps shouldn't. Skipping the removal means the next person on this
device receives the previous user's chat notifications.

---

## 4. Log out of all devices

```dart
final ok = await IsmChat.i.unregisterAllPushTokens(); // DELETE /chat/push/device-tokens
if (ok) {
  await IsmChat.i.logout();
}
```

This stops pushes to every device of the user, this one included.
`logout()` only ends the session on this device. Ending the session on other
devices, for example by revoking their user tokens, is up to your backend.

---

## 5. Devices list

```dart
final devices = await IsmChat.i.getPushDevices(); // GET /chat/push/device-tokens
if (devices == null) {
  // Request failed.
} else {
  for (final d in devices) {
    print('${d.platform} ${d.appVersion} ${d.token} '
        '${d.isCurrentDevice ? '(this device)' : ''}');
  }
}
```

`IsmChatPushDeviceModel` has:

- `deviceId`, `platform` (`android`, `ios` or `web`)
- `token`: masked by the server, for display only
- `appVersion`, `sdkVersion`, `createdAt`, `updatedAt`
- `isCurrentDevice`
- `raw`: the server object as received

> The backend response shape isn't final yet. The model reads the list
> from `data`, `deviceTokens`, `devices` or `tokens`, or from a bare list.
> Use `raw` for any field the model doesn't name.

---

## 6. Migrating from the topic

Before device tokens, apps called
`FirebaseMessaging.instance.subscribeToTopic('chat-<userId>')`.

1. Remove that call.
2. Unsubscribe existing installs once, so they don't get pushes twice while
   the backend still sends to the topic:

   ```dart
   unawaited(FirebaseMessaging.instance
       .unsubscribeFromTopic('chat-$userId')
       .catchError((_) {}));
   ```

3. Add the calls from sections 2 and 3.

Handling taps on notifications doesn't change. Keep passing
`RemoteMessage.data` to `IsmChat.i.handleNotificationPayload(...)` from
`onMessageOpenedApp` and `getInitialMessage()`.

---

## Web

- `getToken` needs `vapidKey` (your Web Push certificate key).
- You need a `web/firebase-messaging-sw.js` service worker, as described in the
  FlutterFire messaging docs.
- Use a random, saved `deviceId` per browser (see section 1).

---

## API reference

All four endpoints use the standard user headers (`licenseKey`, `appSecret`,
`userToken`). Their errors never reach your `chatInvalidate` callback, so a
push failure can't log the user out.

| SDK method | Request |
|---|---|
| `registerPushToken(token, appVersion:)` | `POST /chat/push/device-token` with `{token, platform, deviceId, appVersion, sdkVersion}` |
| `unregisterPushToken()` and `logout()` | `DELETE /chat/push/device-token?deviceId=…` (404 counts as done) |
| `unregisterAllPushTokens()` | `DELETE /chat/push/device-tokens` (404 counts as done) |
| `getPushDevices()` | `GET /chat/push/device-tokens` (404 is an empty list) |

The example app shows the full flow:

- `example/lib/controllers/chat_list/chat_list_controller.dart`: register,
  token refresh, logout, and log out of all devices
- `example/lib/views/chat_list.dart`: **Chat settings → Devices** and
  **Log out of all devices**
