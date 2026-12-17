# Isometrik Chat Flutter SDK

## Introduction

`Isometrik Chat Flutter SDK` is a powerful package that provides comprehensive chat functionality for Flutter projects. It offers real-time messaging capabilities using MQTT protocol, extensive customization options, and robust user management features.

## Installation

Add this to your package's `pubspec.yaml` file:

```yaml
dependencies:
  isometrik_chat_flutter:
    git:
      url: https://github.com/isometrikai/isometrik-chat-flutter.git
      ref: main
```

Then run:

```bash
flutter pub get
```

### Requirements

- Flutter 3.38 or later (Dart 3.10).
- Local chat storage is SQLite on Android, iOS, macOS, Windows and Linux,
  bundled through `package:sqlite3` build hooks: no setup and no system
  library needed. The hook downloads a prebuilt, hash-checked SQLite binary
  during the build. For CI without internet access, point it at a mirror or
  the system library in your app's `pubspec.yaml`:

  ```yaml
  hooks:
    user_defines:
      sqlite3:
        # $RELEASE_TAG: e.g. sqlite3-3.9.3; $FILENAME: e.g. libsqlite3.arm64.macos.dylib
        url_pattern: "https://your-mirror.example/$RELEASE_TAG/$FILENAME"
  ```

  See [sqlite3's hook options](https://github.com/simolus3/sqlite3.dart/blob/main/sqlite3/doc/hook.md).
- Apps upgrading from a Hive-based SDK version need no action: existing chats,
  drafts and unsent messages move to SQLite automatically on first launch
  (see [docs/MODULE_DATA.md](./docs/MODULE_DATA.md#moving-older-installs-from-hive)).
- Android builds need the Android API 37 platform. The SDK keeps the
  database key with `flutter_secure_storage`, which comes with the SDK (you
  do not add it yourself); its version 11 builds against API 37. Gradle
  installs that platform on the first build when your Android SDK licences
  are accepted. On a build machine that cannot install it, add
  `flutter_secure_storage: ^10.3.0` to your app's dependencies to pin the
  older version; the SDK works with 10.x too.
- To encrypt chats stored on the phone, follow
  [Encrypt the local database](#encrypt-the-local-database-recommended)
  below. It is off until your app turns it on.

### Encrypt the local database (recommended)

On Android and iOS the SDK can encrypt everything it stores on the phone:
chats, messages, drafts and unsent messages. Your app turns it on with one
change; the SDK handles the key and the rest.

**1. Add these lines to your app's `pubspec.yaml`**, at the top level:

```yaml
hooks:
  user_defines:
    sqlite3:
      source: sqlite3mc
```

They must be in the app's own `pubspec.yaml`: Flutter ignores this section
in a package's pubspec, so the SDK cannot turn it on for you. These lines
are all your app adds; the SDK brings everything else, including the
secure storage for the key. If your pubspec already has a `hooks:` section
(for example the `url_pattern` above), add `source: sqlite3mc` under its
`sqlite3:` key rather than a second section.

**2. Rebuild the app.** Stop it and run it again, or make a new release
build. Hot reload and hot restart keep the old SQLite library.

**3. Check that it is on.** After the SDK has initialized:

```dart
final encrypted = IsmChatConfig.dbWrapper?.isEncrypted ?? false;
```

The debug log shows `[OPENED] - IsmChat database (SQLite, encrypted)`.
Without step 1 it shows, once per launch:
`IsmChat DB: stored unencrypted. To encrypt it, add sqlite3mc to your pubspec.yaml`.

**What happens on your users' phones**

- New installs start encrypted.
- Existing installs are encrypted in place on the first launch of the new
  build; nothing is lost. Installs still on the Hive store of older SDK
  versions move straight into the encrypted database, and the old
  unencrypted copy is deleted right away.
- The key is random (256-bit), made on the phone at first launch and kept in
  the iOS Keychain or Android Keystore. It never leaves the device and is not
  included in backups. There is no key for you to create, store or rotate.
- If the key is gone, for example when the app's data is restored onto a
  new phone, the old file cannot be read. The SDK then starts a new database
  and reloads chats from the server. Only messages that were still waiting
  to be sent offline are lost.
- If you later remove the lines, the encrypted file can no longer be read,
  and the SDK starts a new database the same way.

**Good to know**

- **Free:** it uses SQLite3MultipleCiphers (MIT licence). No licence key and
  no fees.
- **Speed and size:** in our test with 100,000 messages, opening a
  500-message chat took 1.5 ms instead of 0.9 ms, and saving an incoming
  message 0.15 ms instead of 0.09 ms. The app grows by about 280 KB per CPU
  architecture.
- **Not encrypted:** web (browser storage), and photos, videos and documents
  the SDK saves to the device: those are separate files, not part of the
  database.
- **Your own databases:** the setting changes the SQLite library for the
  whole app. Databases you open yourself with `sqlite3` or `drift` stay
  unencrypted unless you give them a key, and keep working as before.
  Plugins that use the system's SQLite, such as `sqflite`, are not affected.

## Platform Setup

For detailed setup instructions, please refer to the platform-specific guides and you need to add your project level platforms:

- [Android](./README_android.md)

- [iOS](./README_ios.md)

- [Web](./README_web.md)

## Basic Configuration

The Isometrik Chat Flutter SDK requires initial configuration for:

1. Account Configuration

   - Account ID
   - Project ID
   - Keyset ID
   - License key
   - App secret
   - User secret
   - MQTT host and port

2. Feature Configuration
   - Attachment types (image, video, location, contact, voice)
   - UI customization
   - Chat themes
   - Message bubble types

## Chat SDK Usage

The Isometrik Chat Flutter SDK supports various use cases to enhance your chat functionality:

1. Configuration : Set the configuration for account ID, project ID, keyset ID, license key, app secret, user secret, MQTT host, and port.
2. Attachments and Features: Specify the types of attachments and features you need in the chat.(e.g., image, video, location, contact, voice)
3. Customization: Customize the chat UI by setting the chat theme, chat bubble color, and message bubble type
4. User Management: Manage users by setting the user ID, user name, and user avatar.
5. Chat History: Retrieve chat history from local database of device with conversationId and opponentUserId.
6. Chat Message: Send chat messages with text, image, video, location, contact, and voice attachments.
7. Configuration Objects: Create configuration objects for the app and user.
8. Start a chat: you'll need to integrate the `IsmChatApp` widget into your application

```dart
IsmChatApp(
    context: context,
    chatPageProperties: chatPageProperties(),
    conversationProperties: conversationProperties(),
    chatTheme: chatTheme(),
    chatDarkTheme: chatDarkTheme(),
    loadingDialog: CircularProgressIndicator(),
    noChatSelectedPlaceholder: Text('No chat selected'),
    sideWidgetWidth: 300,
    fontFamily: 'OpenSans',
    conversationParser: (conversationData) () {
        // parse conversation data
    } ,
    conversationModifier: (conversationData) () {
        // modify conversation data
        } ,
);
```

### Contact message profile UI (avatar)

If you want to reuse your app’s avatar/profile widget inside **contact messages**
(`IsmChatCustomMessageType.contact`), set `contactMessageAvatarBuilder`:

```dart
IsmChatPageProperties(
  contactMessageAvatarBuilder: (context, contact) {
    // Return your app avatar widget.
    // Return null to use SDK default avatar.
    return null;
  },
)
```

##### Required Parameters

- `context`: The BuildContext of the application.
- `chatPageProperties`: The properties for the chat page.
- `conversationProperties`: The properties for the conversation.

##### Optional Parameters

- `chatTheme`: The light theme for the chat.
- `chatDarkTheme`: The dark theme for the chat.
- `loadingDialog`: A custom loading dialog widget.
- `noChatSelectedPlaceholder`: A custom widget to display when no chat is selected.
- `sideWidgetWidth`: The width of the side widget for web chat.
- `fontFamily`: The font family to use for the chat.
- `conversationParser`: A callback to parse conversation data from the API.
- `conversationModifier`: A callback to modify conversation data.

## Core Methods Documentation

9. Initialize Chat and MQTT: The initialize method sets up the necessary configurations for using the `Isometrik Chat Flutter SDK` in your Flutter project. This method must be called before using any other features of the Isometrik Chat Flutter SDK.And Manually initializes the MQTT (Message Queuing Telemetry Transport) protocol for real-time messaging. .

```dart
    IsmChat.i.initialize({
        required IsmChatCommunicationConfig communicationConfig,
        required GlobalKey<NavigatorState> kNavigatorKey,
        bool useDatabase = true,
        String databaseName = IsmChatStrings.dbname,
        NotificaitonCallback? showNotification,
        BuildContext? context,
         IsmMqttProperties? mqttProperties,
    })
```

### Required Parameters

- `communicationConfig`: The configuration for the MQTT communication.
- `kNavigatorKey`: A global key for the navigator state that is used for navigation and context management throughout the chat application. This key is essential for:
  - Managing navigation between different chat screens
  - Showing dialogs and bottom sheets
  - Accessing the current context for UI operations
  - Handling back navigation
  - Managing route transitions

Example usage:

```dart
final GlobalKey<NavigatorState> kNavigatorKey = GlobalKey<NavigatorState>();

// In your MaterialApp
MaterialApp(
  navigatorKey: kNavigatorKey,
)
```

Note: Make sure to use the same `kNavigatorKey` instance in both your `MaterialApp` and the `IsmChat.initialize()` call to ensure proper navigation and context management throughout the chat application.

11. Add listener for MQTT events: Adds a listener to handle MQTT events. This is useful for responding to real-time message updates and other events.

```dart
IsmChat.i.addEventListener( (listener){
     // Handle MQTT events
})
```

12. Remove MQTT listener events: Remove listener which you added addMqttListenerto handle MQTT events.

```dart
IsmChat.i.removeEventListener((event) {
    // Handle MQTT events
})
```

13. This method is use to listen for MQTT events, which are typically messages or notifications received in real-time through the MQTT protocol.Call this method when assuming that the MQTT connection is already established.

```dart
    final eventModel = EventModel();
    IsmChat.i.listenMqttEvent(
        event: eventModel,
        showNotification: (notification) {
        // Handle notification display
        },
    );
```

14. `Only For Web`: This method is use when you need to ensure that the third column is visible or not in web flow. Their visibility based on user actions or web flow state.

```dart
    // Show the third column if needed
    IsmChat.i.showThirdColumn();

     // Close the third column if needed
     IsmChat.i.clostThirdColumn();
```

15. `Only For Web`: This method use to assign null on the current conversation.

```dart
    IsmChat.i.changeCurrentConversation();
```

16. `Only For Web`: This method use to update the chat page controller.

```dart
    IsmChat.i.updateChatPageController();
```

17. This method use for showing Block un Block Dialog

```dart
    IsmChat.i.showBlockUnblockDialog();
```

18. This method use for retrieves all conversations from the local database and returns a list of `IsmChatConversationModel` objects.

```dart
    final conversations = await IsmChat.i.getAllConversationFromDB();
```

19. This methid use for retrieves the list of users who are not blocked and returns a list of `SelectedMembers` objects.

```dart
    final selectedMembers = await IsmChat.i.getNonBlockUserList();
```

20. This property retrieves all conversations of the current user and returns a list of `IsmChatConversationModel` objects.

```dart
    final conversations = await IsmChat.i.userConversations;
```

21. This property retrieves the total count of unread conversations and returns an integer value.

```dart
     final unreadCount = await IsmChat.i.unreadCount;
```

22. This method use for clears all local chat data stored in the database, removing all conversations, messages, and other related data.

```dart
    await IsmChat.i.clearChatLocalDb();
```

23. This method use for retrieves all conversations from the local database and updates the conversation list.

```dart
    await IsmChat.i.getChatConversation();
```

24. Update conversation with metadata:
    Updates a specific conversation with additional metadata. This can be used to store custom information related to the conversation.

```dart

    await IsmChat.i.updateConversation(
        conversationId: 'conversation_id',
        metaData: IsmChatMetaData(title: 'New Title'),
    );
```

25. This method use for updates the settings of a conversation. It requires the conversation ID and the new events.

```dart
    await IsmChat.i.updateConversationSetting(
    conversationId: 'conversation_id',
    events: IsmChatEvents(read: true, unread: false),
    );
```

26. This method use for mute/unmute push notifications for a conversation.

```dart
    await IsmChat.i.updateConversationNotifications(
    conversationId: 'conversation_id',
    pushNotification: false, // mute
    );
```

27. This method use for retrieves the total count of conversations. It returns a future that resolves to an integer representing the count.

```dart
    int conversationCount = await IsmChat.i.getChatConversationsCount();
```

28. This method use for retrieves the total count of messages in a conversation. It returns a future that resolves to an integer representing the count.

```dart
    int messageCount = await IsmChat.i.getChatConversationsMessageCount(
    converationId: 'conversation_id',
    senderIds: ['sender_id_1', 'sender_id_2'],
    );
```

29. This method use for retrieves the details of a conversation. It returns a future that resolves to an `IsmChatConversationModel` object.

```dart
    IsmChatConversationModel? conversationDetails = await IsmChat.i.getConverstaionDetails(
    conversationId: 'conversation_id',
    includeMembers: true,
    );
```

30. Block/Unblock : Allows users to manage their chat interactions by blocking unwanted user and unblocking them when necessary

```dart
await IsmChat.i.unblockUser({
    required String opponentId
}),

await IsmChat.i.blockUser({
    required String opponentId
})
```

31. This method use for fetch a list of chat messages from the API for a given `conversationId` and `lastMessageTimestamp`. It also allows specifying the `limit` and `skip` parameters for pagination, as well as an optional `searchText` for filtering messages.

```dart
final messages = await IsmChat.i.getMessagesFromApi(
  conversationId: 'conversation123',
  lastMessageTimestamp: 0,
  limit: 20,
  skip: 0,
  searchText: '',
);
```

31. Delete chat : Deletes a specific chat conversation. This is useful for allowing users to remove unwanted conversations.

```dart
await IsmChat.i.deleteChat(conversationId);
```

32. This method use for deletes a chat from the database with the specified Isometrick chat ID.

```dart
   bool isDeleted = await IsmChat.i.deleteChatFormDB('isometrickChat123', conversationId: 'conversation123');
```

33. This method use for all messages in a conversation with the specified ID.

```dart
   await IsmChat.i.clearAllMessages('conversation123', fromServer: true);
```

34. Exits a group with the specified admin count and user admin status.

```dart
  await IsmChat.i.exitGroup(adminCount: 2, isUserAdmin: true);
```

35. This function allows you to start a chat with a user from anywhere in your app. It requires the user's name, user identifier, and user ID. You can also pass additional metadata, a callback to navigate to the chat screen, and more.

```dart
    await IsmChat.i.chatFromOutside(
    name: 'John Doe',
    userIdentifier: 'john.doe@example.com',
    userId: '12345',
    metaData: IsmChatMetaData(
        title: 'Hello, World!',
        description: 'This is a sample chat.',
    ),
    onNavigateToChat: (context, conversation) {},
    );
```

36. This function allows you to start a conversation with a user from anywhere in your app, using an existing conversation model. It requires the conversation model, and optionally a callback to navigate to the chat conversation, a duration for the animation, and a flag to show a loader.

```dart
    IsmChatConversationModel conversation = IsmChatConversationModel(
    id: '12345',
    title: 'Hello from outside!',
    description: 'This is a test message.',
    );

    await IsmChat.i.chatFromOutsideWithConversation(
    ismChatConversation: conversation,
    onNavigateToChat: (context, conversation) {},
    );
```

37. This method is used to fetch a message on the chat page. It can be used to retrieve a message from a broadcast or a regular chat.

```dart
    await IsmChat.i.getMessageOnChatPage(isBroadcast: true);
```

38. Logout : This method use logs out the current user and clears all local data stored in the app. This is important for ensuring the user's chat session is properly terminated.

```dart
    await IsmChat.i.logout();
```

39. Retrieves a specific conversation by its ID.

```dart
final conversation = await IsmChat.i.getConversation(conversationId: 'conversation-123');
```

40. Subscribe to multiple MQTT topics for receiving messages.

```dart
IsmChat.i.subscribeTopics(['sports', 'politics', 'technology']);
```

41. Unsubscribe from MQTT topics to stop receiving messages.

```dart
IsmChat.i.unSubscribeTopics(['sports', 'politics', 'technology']);
```

42. Retrieves a list of users blocked by the current user.

```dart
final blockedUsers = await IsmChat.i.getBlockUser(isLoading: true);
```

43. Refreshes the current chat page by updating conversation details and messages.

```dart
await IsmChat.i.updateChatPage();
```

44. Retrieves the list of messages in the currently active conversation.

```dart
final messages = IsmChat.i.currentConversatonMessages();
```

45. Fetches a paginated list of chat conversations with search capabilities.

```dart
final conversations = await IsmChat.i.getChatConversationApi(
  skip: 0,
  limit: 20,
  searchTag: "John",
  includeConversationStatusMessagesInUnreadMessagesCount: false,
);
```

46. Retrieves the count of conversations with unread messages.

```dart
await IsmChat.i.getChatConversationsUnreadCount(isLoading: true);
```

47. Sets the current conversation index in the chat interface.

```dart
  IsmChat.i.currentConversationIndex(index: 2);
```

48. Determines whether to show other elements on the chat page.

```dart
 IsmChat.i.shouldShowOtherOnChatPage();
```

49. Searches for conversations based on the provided search value.

```dart
await IsmChat.i.searchConversation(searchValue: "John");
```

50. Retrieves messages from the local database for a specific conversation.

```dart
await IsmChat.i.getMessagesFromDB(conversationId: "conv123");
```

51. Updates an existing message in the chat system.

```dart
final updatedMessage = IsmChatMessageModel();
await IsmChat.i.updateMessage(message: updatedMessage);
```

52. Updates the metadata of a specific message in a conversation.

```dart
await IsmChat.i.updateMessageMetaData(
  messageId: "msg123",
  conversationId: "conv123",
  isOpponentMessage: false,
  metaData: IsmChatMetaData()
);
```

53. Updates the metadata of a specific message in a conversation.

```dart
await IsmChat.i.updateMessageMetaData(
  messageId: "msg123",
  conversationId: "conv123",
  isOpponentMessage: false,
  metaData: IsmChatMetaData()
);
```

54. Get or set a tag associated with the chat instance.

```dart
// Get current tag
print(IsmChat.i.chatPageTag);

// Set new tag
IsmChat.i..chatPageTag = 'new-tag';
```

## Slack-style threads (optional)

Replies grouped under a root message, in their own thread panel, with a
"N replies" badge in the channel. **Off by default** — existing integrations
keep the current inline-reply chat unchanged.

```dart
// Turn it on at init…
await IsmChat.i.initialize(
  communicationConfig: config,
  kNavigatorKey: navigatorKey,
  threadsEnabled: true,
);

// …or at runtime (e.g. from a settings switch)
await IsmChat.i.setThreadsEnabled(true);

// Open a thread, or drive one from your own UI
await IsmChat.i.openThread(message);
await IsmChat.i.sendThreadReply(parent: message, text: 'On it');
```

Threads support everything the channel does: photos, videos, camera, voice
notes, documents, location and contacts (the composer opens the same attachment
sheet), "Also send to channel", nested replies, and offline queueing with
retry.

Requires backend `chat-messages` v1.1.0+. Full guide:
[docs/THREADS.md](docs/THREADS.md).

## Push notifications

Chat pushes go to each device's registered **FCM token**. The SDK no longer
uses an FCM topic, so don't subscribe to `chat-<userId>`.

```dart
await IsmChat.i.initialize(...); // deviceId: stable and unique per device
final token = await FirebaseMessaging.instance.getToken(); // FCM token, iOS too
if (token != null) {
  await IsmChat.i.registerPushToken(token, appVersion: appVersion);
}
FirebaseMessaging.instance.onTokenRefresh.listen(
  (token) => IsmChat.i.registerPushToken(token, appVersion: appVersion),
);

await IsmChat.i.logout(); // removes this device's token on its own
await FirebaseMessaging.instance.deleteToken(); // in case logout was offline

await IsmChat.i.unregisterAllPushTokens(); // "log out of all devices"
final devices = await IsmChat.i.getPushDevices(); // devices list
```

Full guide: [docs/PUSH_NOTIFICATIONS.md](docs/PUSH_NOTIFICATIONS.md).

<!-- ## Contributing

We welcome contributions to the Isometrik Chat Flutter SDK! Please follow these steps:

1. Fork the repository
2. Create your feature branch (`git checkout -b feature/AmazingFeature`)
3. Commit your changes (`git commit -m 'Add some AmazingFeature'`)
4. Push to the branch (`git push origin feature/AmazingFeature`)
5. Open a Pull Request


## License

This project is licensed under the [LICENSE NAME] - see the LICENSE file for details.

## Support

For support:
- Email: support@isometrik.com
- Documentation: [Link to documentation]
- Issue Tracker: [Link to issue tracker] -->
