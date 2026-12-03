## Unreleased

### Added

- **Error and analytics events (`onEvent`).** New optional
  `IsmChat.i.initialize(onEvent: ...)` / `IsmChatConfig.onEvent` receives an
  `IsmChatSdkEvent` for:
  - every REST call (`api_result` with path-only endpoint, method, status,
    duration and error type `timeout` / `socket` / `http_4xx` / `http_5xx` /
    `exception`)
  - repository failures (`repo_error` with the operation name, deduplicated
    against `api_result`)
  - MQTT disconnect, reconnect, subscribe and connect/auth failures
  - media upload and download failures
  - a few previously silent internal catches

  Events never carry headers, bodies, message text, media URLs or raw user
  ids, and exceptions are passed as a sanitized `IsmChatSdkException`.
  `chatInvalidate` behaviour is unchanged (non-2xx only).
  See `docs/ANALYTICS_EVENTS.md`.
- **Injectable HTTP client.** `IsmChat.i.initialize(httpClient: ...)` /
  `IsmChatConfig.httpClient` is used for all chat REST calls and is never
  closed by the SDK.

- **Slack-style message threads (opt-in).** `IsmChatConfig.threadsEnabled`
  (`IsmChat.i.initialize(threadsEnabled: true)` or
  `IsmChat.i.setThreadsEnabled(...)` at runtime) switches the chat to a
  threaded model: a thread panel per root message, an "N replies" footer, a
  "Reply in thread" focus-menu action, nested replies, "also send to channel",
  and realtime routing that keeps thread replies out of the channel list.
  Requires backend `chat-messages` v1.1.0+. Default `false` keeps the existing
  inline-reply experience unchanged. See `docs/THREADS.md`.
  - New: `IsmChatThreadCoordinator`, `IsmChatThreadRepository`,
    `IsmChatThreadViewModel`, `IsmChatThreadController`/`IsmChatThreadBinding`,
    `IsmChatThreadView`, `IsmChatThreadFooter`, `IsmChatThreadMessageTile`,
    `IsmChatThreadComposer`, `IsmChatThreadsToggleTile`,
    `IsmChatThreadTheme`, `IsmChatThreadProperties`, `IsmChatFeedType`,
    `IsmChatFeature.threadReply`, `IsmChatFocusMenuType.replyInThread`.
  - `IsmChatMessageModel` gained `threadRootId`, `replyCount` and
    `lastThreadReplyAt` (all server-set, `null` on legacy messages).
  - `IsmChat.i`: `threadsEnabled`, `setThreadsEnabled`, `openThread`,
    `openThreadRoot`, `getThreadReplies`, `getThreadReplyCount`,
    `sendThreadReply`.
  - **Attachments in threads.** The thread composer opens the channel's own
    attachment sheet; photos, videos, camera, voice notes, documents, location
    and contacts are posted as thread replies through the existing pipelines
    (uploads, progress, storage-quota gate and offline retry unchanged), via
    the new `IsmChatThreadSendTarget` + `IsmChatPageController.threadSendTarget`.
    Media replies render in the panel with the SDK's message widgets. Turn the
    paperclip off with `IsmChatThreadProperties(showAttachments: false)`.
  - **Offline thread replies.** Thread replies are queued in the pending box
    and retried on reconnect as thread replies (`showInConversation` is now
    preserved when re-sending any queued message, instead of being forced to
    `true`), and still-queued replies are merged back into the panel on reopen.

### Changed

- Debug request and response logs now mask `licenseKey`, `appSecret`,
  `userToken`, `userSecret`, `Authorization` and similar keys, and log upload
  bytes as `<N bytes>`.
- `IsmChatPageController.sendMessage` accepts an optional `localEcho`; media,
  audio, document, location and contact pipelines now add their local row via
  `addLocalOutgoingRow` and update it via `mutateLocalRow` / `localOutgoingRow`,
  so a row composed inside a thread is owned by the thread panel. Channel sends
  are unaffected.

### Fixed

- **Keyboard, emoji and attachments share one area** in the chat and thread
  composers, so swapping them no longer moves the composer. On iOS the
  keyboard replaces a panel in place instead of sliding up; Android keeps its
  system animation over a still panel. Panels match the measured keyboard
  height per orientation, also after a restart, and emoji / GIF search stays
  visible above the keyboard. No host changes needed, but the iOS app must be
  rebuilt (native plugin change). New: `IsmChatComposerPanelLayout`.
- **The chat list updates right away.** The last message, order and unread
  count of a chat no longer wait for a full database reload after a send, on
  back press or for an incoming message. A reload that started earlier cannot
  bring back the old text or count.
  - New: `IsmChatConversationsController.updateConversationRow` (change one
    row on screen, then save it), `showConversationRow` and
    `canPreviewMessage`. `updateLastMessagOnCurrentTime` gained an optional
    `save` (default `true`).
- Delivered and read requests run in the background, so a slow one no longer
  delays other incoming messages. They stay in order within a chat.
- A burst of messages no longer sends one total-unread request per message.
- A late send result no longer replaces a newer last message, and a failed
  send shows the error icon in the chat list.
- Opening another chat right after leaving one no longer breaks the new chat
  or changes its last message.

## 0.0.1

- Initial folder structer for architecture
