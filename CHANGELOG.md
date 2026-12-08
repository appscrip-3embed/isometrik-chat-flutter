## Unreleased

### Added

- **WhatsApp-style attachment panel with an inline photo gallery.** The
  mobile attachment panel now has a grab handle and pill-shaped tiles, and
  closes with a drag down. With `AttachmentConfig(showInlineGallery: true)`
  (iOS / Android, off by default) recent photos and videos peek under the
  tiles; dragging or scrolling them up opens a full gallery over the chat
  with Photos | Albums, numbered multi-select (up to
  `IsmChatConstants.maxOutboundPickerAttachments`) and a send bar. X, a drag
  down, a tap on the dimmed chat or Android back returns to the panel; a
  second back closes it. Picks go through the existing media preview, in
  chats and threads. Adds the `photo_manager` dependency; host permission
  setup is in `README_android.md` / `README_ios.md`. Without photo access the
  panel shows tiles only and the Photos tile keeps using the system picker.
  `IsmChatAttachmentCardTheme` gained optional gallery colors and styles
  (`handleColor`, `tileBorderRadius`, `scrimColor`, `galleryBackgroundColor`,
  `headerTextStyle`, `headerIconColor`, `segment*`, `secondaryTextStyle`,
  `selection*`, `thumbnailPlaceholderColor`, `durationTextStyle`,
  `bottomBarColor`); `IsmChatAttachmentBoard` gained optional
  `onAssetsPicked` / `onClose`; `IsmChatPageController.openInlineGalleryAssets`
  is new.

- **`IsmChatThemeData.searchBarTheme` (`IsmChatSearchBarTheme`).** One theme
  for every SDK search field: conversation list (`IsmChatSearchConversation`),
  user / member pickers (create conversation, broadcast, forward, add
  participants, public / open lists, broadcast members), global search and
  GIF / sticker search. Sets `border`, `backgroundColor`, `height`, `padding`,
  `hintStyle`, `inputStyle`, `searchIconSize`, `iconColor` and `cursorColor`,
  e.g. `border: InputBorder.none` removes the outline on the picker screens
  that hosts could not reach before. Null fields keep today's look; values
  passed to a widget's constructor still win. `IsmChatInputField` gained an
  optional `border` (all states) so the global search field (Conversations /
  Messages / People) follows the theme border too.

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
- **Select all / deselect all on the Manage Storage screen.** The app bar now
  has a "Select all" action (no long-press needed), and in selection mode the
  action toggles to "Deselect all" once every visible row is selected
  (selection mode stays open so the user can pick again). New:
  `IsmChatStorageQuotaController.areAllVisibleSelected`,
  `deselectAllVisible`, `toggleSelectAllVisible`;
  `IsmChatStorageManagementProperties.deselectAllTooltip` and
  `deselectAllIcon`.

### Changed

- **Chat header 3-dot menu can be hidden.** New
  `IsmChatPageHeaderProperties.showMoreMenu` (default `true`, so existing
  integrations are unchanged). Set `false` to hide the overflow menu (search,
  wallpaper, block, clear chat, delete group, `popupItems`).
- **Wallpaper row in contact / group info.** When
  `IsmChatFeature.chageWallpaper` is enabled, a **Wallpaper** row appears below
  **Mute notifications** and opens the wallpaper picker. Icon override:
  `IsmChatConversationInfoAssets.wallpaperIcon`.
- **Group info participant sheet.** Tapping another participant in group info
  now opens the same profile sheet as tapping an @mention
  (`IsmChatUserProfileSheet`: Message, host actions, Info). Group admins also
  get **Make group admin** / **Dismiss as admin** and **Remove from group**
  there, in place of the old `IsmChatGroupAdminDialog` (still exported).
  New: `showUserProfileSheet(..., fromGroupInfo:)`,
  `IsmChatUserProfileSheet.groupMember`,
  `IsmChatPageController.confirmToggleGroupAdmin` and
  `confirmRemoveGroupMember`.
- **Redesigned SDK popups.** `IsmChatAlertDialogBox` (used by every delete,
  clear, block, exit-group, remove-member, error and permission popup) is now a
  rounded card (same background as the long-press message menu) with a
  centred title and body, and stacked
  full-width buttons in the host primary colour: the primary action is filled,
  extra actions are tonal and Cancel is a quiet text button. A short
  scale-in animation and haptics were added. Existing constructor arguments keep
  working. New optional arguments: `tone` (`IsmChatDialogTone`), `icon` and `body`.
  - `IsmChatDialogTheme` gained optional `accentColor`, `destructiveColor`,
    `warningColor`, `cancelTextStyle`, `buttonRadius` and `showIcon` (icon
    badge, off by default); unset
    values follow `IsmChatThemeData.primaryColor` (set `destructiveColor` to
    opt into red for delete / block / leave popups).
    Default popup radius is now 20.
  - `IsmChatConfirmationRequest` gained optional `tone` / `icon`
    (defaults derived from `type`), and `IsmChatConfirmationAction` gained
    `isDestructive`, so `chatConfirmationPresenter` UIs can style actions.
- **WhatsApp-style long-press overlay (mobile).** The reaction picker is now a
  frosted pill with up to seven quick reactions and a "+" that expands to all
  of them (your current reaction is highlighted, emojis pop in staggered). The
  context menu is a wider frosted card with leading outlined icons, larger
  labels, Delete in red text instead of a red-filled row, and Select under a
  divider. The backdrop is a lighter blur/dim, and the overlay fades + scales
  in. Message bubble, actions and web overlay are unchanged.
  - `IsmChatFocusedMessageTheme` gained optional `menuBackgroundColor`,
    `menuLabelColor`, `menuIconColor`, `destructiveColor`, `dividerColor`,
    `menuBorderRadius`, `reactionBarBackgroundColor`, `reactionSelectedColor`,
    `barrierColor` and `barrierBlur`. Existing `width`, `hight`, `fontSize` and
    `iconSize` now also apply on mobile. Header popup colors still apply when
    these are unset.
- **Friendlier popup copy (EN / FR / PT).** Titles are short questions, bodies
  explain the consequence, and buttons name the action ("Remove", "Make admin",
  not "Okay"). Hardcoded English ("Exit …?", "Storage full", "File too large",
  encoder errors, admin toasts) moved to l10n keys. `okay` now reads "OK".
- **Make / dismiss group admin now ask for confirmation.** New
  `IsmChatConfirmationType.makeAdmin`, `.revokeAdmin` and `.removeMember`
  (plus matching `IsmChatConfirmationActionId`s). **Host apps that `switch` over
  these enums without a `default` branch must handle the new values.**
- `IsmChatPageController.sendMessage` accepts an optional `localEcho`; media,
  audio, document, location and contact pipelines now add their local row via
  `addLocalOutgoingRow` and update it via `mutateLocalRow` / `localOutgoingRow`,
  so a row composed inside a thread is owned by the thread panel. Channel sends
  are unaffected.

### Fixed

- **Thread long-press menu shows the thread row, not a chat bubble.**
  Long-pressing a message in the thread panel now lifts that row (avatar,
  name, time, body) onto a rounded card in the panel's background above the
  menu, instead of drawing it as a channel bubble — also when the press lands
  on an image, video, file or plain-text block inside the row (previously
  that opened just the media bubble). New optional `preview`
  parameter on `IsmChatFocusMenu`, `showOverlay` and `onMessageLongPress`
  replaces the bubble in the mobile overlay.
- "Manage storage" in the storage-full popup no longer pops the screen behind
  the dialog (the action popped the route twice).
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
