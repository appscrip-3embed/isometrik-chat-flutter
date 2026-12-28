# Mark as Unread

Users can mark a message as unread. The chat gets its unread badge back, and the "N unread messages" divider sits above that message when the chat is opened again. The Web SDK behaves the same (`markUnreadEnabled`).

## Enable (opt-in)

```dart
IsmChatPageProperties(
  features: [
    ...ismChatDefaultPageFeatures,
    IsmChatFeature.markMessageUnread,
  ],
)
```

Without it, the menu item is not shown and `IsmChat.i.markMessageUnread` returns `false`.

## Behaviour

- **Menu:** **Mark as unread** shows on own and received messages. It is hidden for deleted, unsent and status messages, in broadcasts and in the thread panel.
- **After the tap:** the user stays in the chat. The SDK does not mark that chat read again until it is reopened or the user sends a message.
- **Reopening:** the divider goes above the marked message and the chat is marked read. If the message is on an older page, the divider shows once that page is loaded.
- **Errors:** nothing changes and "Unable to mark as unread" is shown.
- **Counts:** the badge uses the server's count after a list refresh. The divider counts every message below it, own ones included.
- **Other devices:** they get the server's count on their next list refresh. The marked message itself is remembered only on this device.

## Custom UI

```dart
final accepted = await IsmChat.i.markMessageUnread(
  conversationId: conversationId,
  messageId: messageId,
);
```

## Backend contract

`PUT /chat/messages/unread` with `{ conversationId, messageId }`.

## Implementation map

| Area | Location |
|------|----------|
| Pausing reads, marking, count | `IsmChatMarkUnreadCoordinator` |
| Menu gate | `IsmChatMessageModel.canShowMarkUnreadInFocusMenu` |
| Marked message | `IsmChatConversationModel.markedUnreadMessageId` |
| Divider | `_placeUnreadDivider` in `get_message.dart` |
