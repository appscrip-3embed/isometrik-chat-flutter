# SDK error and analytics events (`onEvent`)

The chat SDK reports API results, repository failures, MQTT connection problems
and media failures through one optional callback. Use it to forward failures to
Sentry (or any other crash or analytics tool).

```dart
await IsmChat.i.initialize(
  // ...
  onEvent: (IsmChatSdkEvent event) {
    // see "Sentry example" below
  },
  httpClient: myHttpClient, // optional, see "Custom HTTP client"
);
```

You can also set or replace it at runtime with `IsmChatConfig.onEvent = ...`.

Without a callback the SDK does no extra work.

## Event shape

| Field | Type | Notes |
| --- | --- | --- |
| `source` | `IsmChatEventSource` | `api`, `mqtt`, `media`, `internal` |
| `name` | `String` | See the catalog below |
| `isError` | `bool` | `false` = breadcrumb / analytics only |
| `endpoint` | `String?` | URL **path only**, e.g. `/chat/messages`. No host, no query |
| `method` | `String?` | `GET`, `POST`, `PUT`, `PATCH`, `DELETE` |
| `statusCode` | `int?` | HTTP status, when there was a response |
| `durationMs` | `int?` | Request time, or reconnect time for `mqtt_reconnect_completed` |
| `errorType` | `IsmChatEventErrorType?` | `timeout`, `socket`, `http_4xx`, `http_5xx`, `exception`, `disconnect` (use `.wireName`) |
| `message` | `String?` | Sanitized, at most 160 characters, URLs replaced by `<url>` |
| `conversationId` | `String?` | When the failing operation knows it |
| `messageId` | `String?` | When the failing operation knows it |
| `topic` | `String?` | MQTT topic with the user id replaced by a 12-char sha256 prefix |
| `operation` | `String?` | Repository method name for `repo_error`, e.g. `getChatMessages` |
| `exception` | `Object?` | Always an `IsmChatSdkException` (`originalType` + sanitized `message`) |
| `stackTrace` | `StackTrace?` | Original stack trace |

`event.toMap()` returns every field except `exception` and `stackTrace`. Null
fields are left out, so the map can go straight into breadcrumb `data`.

## Event catalog

| Source | Name | isError | When |
| --- | --- | --- | --- |
| api | `api_result` | status not 2xx, timeout, or network error | Every chat REST call |
| api | `repo_error` | true | A repository caught an exception (usually a parse error) and returned `null`. Network errors already reported as `api_result` are **not** reported again |
| media | `media_upload_result` | status not 2xx, timeout, or network error | Upload to the presigned URL. `endpoint` is always `presigned_upload`. An upload the user cancels is not reported. Timeout means 60 s without progress |
| media | `media_download_failed` | true | Media download failed: status not 2xx, network error, or 60 s without data (`timeout`). `endpoint` is null |
| mqtt | `mqtt_disconnected` | false | The broker connection dropped (also happens on app background and network switches) |
| mqtt | `mqtt_disconnect_persisted` | true* | Still disconnected after the 3 s grace window. *`false` after a deliberate disconnect |
| mqtt | `mqtt_reconnect_started` | false | The broker auto-reconnect cycle started |
| mqtt | `mqtt_reconnect_completed` | false | Auto-reconnect succeeded. `durationMs` = time since start |
| mqtt | `mqtt_subscribe_failed` | true | A topic subscription failed. `topic` is hashed |
| mqtt | `mqtt_connect_failed` | true | A (re)connect attempt failed |
| mqtt | `mqtt_auth_failed` | true | The broker rejected the credentials. Reconnects pause until `setup` runs with new credentials |
| internal | `notification_display_failed` | true | Showing a local notification threw |
| internal | `chat_list_init_step_failed` | true | A background chat-list init step (pending messages, storage usage) threw |
| internal | `chat_page_arguments_invalid` | false | Route arguments were not a map. A fallback was used |
| internal | `camera_dispose_failed` | false | Camera cleanup race (harmless) |
| internal | `attachment_overlay_remove_failed` | false | Overlay already removed (harmless) |
| internal | `message_overlay_remove_failed` | false | Message focus-menu overlay already removed (harmless) |
| internal | `db_migration_started` | false | An install of a Hive-based version is being moved to SQLite (once). `operation` = `hive_to_sqlite` |
| internal | `db_migration_completed` | false | The move finished. `durationMs`; `message` = row counts, e.g. `conversations=12 messages=3400 pending=2 values=9 skipped=0` |
| internal | `db_migration_failed` | true | The move failed. This session keeps using Hive and the next launch retries. `message` and `exception` describe the failure |

Behavior unchanged from earlier versions:

- `chatInvalidate` is still called only for non-2xx responses. A timeout returns
  `errorCode: 1000` and is reported only through `onEvent`.
- Network errors are still rethrown to repositories, so offline sends stay pending.

## Privacy guarantees

Events **never** contain:

- request headers (licenseKey, appSecret, userToken, userSecret, Authorization)
- request or response bodies
- message text
- media URLs or presigned URLs
- query strings
- raw user ids in MQTT topics

Raw exceptions are never forwarded. For example, `ClientException.uri`,
`FormatException.source` and `DioException.requestOptions` can carry URLs,
payloads or headers. Each one is replaced by an `IsmChatSdkException` holding
only the type name and a sanitized message. The original stack trace is kept.

Debug console logs (`kDebugMode` only) mask the same secret keys, e.g.
`licenseKey: lic-…(36)`. Upload bytes are logged as `<N bytes>`.

## Sentry example

```dart
import 'package:sentry_flutter/sentry_flutter.dart';

void onChatEvent(IsmChatSdkEvent event) {
  Sentry.addBreadcrumb(Breadcrumb(
    category: 'chat.${event.source.name}',
    message: event.name,
    data: event.toMap(),
    level: event.isError ? SentryLevel.warning : SentryLevel.info,
  ));

  if (!event.isError) return;

  Sentry.captureException(
    event.exception ?? IsmChatSdkException(event.name, event.message ?? ''),
    stackTrace: event.stackTrace,
    withScope: (scope) {
      scope.setTag('chat.source', event.source.name);
      scope.setTag('chat.event', event.name);
      if (event.errorType != null) {
        scope.setTag('chat.error_type', event.errorType!.wireName);
      }
      if (event.endpoint != null) scope.setTag('chat.endpoint', event.endpoint!);
      if (event.operation != null) {
        scope.setTag('chat.operation', event.operation!);
      }
      // Group by what failed, not by the message text.
      scope.fingerprint = [
        event.name,
        event.endpoint ?? event.operation ?? '',
        event.errorType?.wireName ?? '',
      ];
    },
  );
}
```

Tips:

- `api_result` fires for every REST call, including successes. Keep those as
  breadcrumbs, or ignore events with `isError == false` entirely.
- You may want to drop `socket` and `timeout` errors while the device is offline.
  They describe the network, not a bug.
- The callback runs synchronously on the SDK's code path. Keep it cheap.
  Exceptions it throws are caught and logged in debug builds.

## Custom HTTP client

`httpClient` (or `IsmChatConfig.httpClient`) is used for every chat REST call.
Use it for certificate pinning, proxies or an instrumented client such as
`SentryHttpClient`. The SDK never closes it. When it is not set, a short-lived
client is created and closed per request, as before.

Media downloads use their own short-lived `http` client and are reported as
`media_download_failed`.
