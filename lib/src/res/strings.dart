import 'package:isometrik_chat_flutter/src/res/l10n/chat_l10n.dart';

/// SDK UI copy. Localized via [IsmChatL10n] (`en` / `fr` / `pt`).
///
/// Internal / protocol keys stay as English constants and are not translated.
/// Chat message bodies are never translated here.
///
/// Switch language from the host app:
/// ```dart
/// IsmChat.i.setLocale(const Locale('fr'));
/// ```
class IsmChatStrings {
  const IsmChatStrings._();

  static const String name = 'Isometrik Flutter Chat';
  static const String dbname = 'isometrik_chat_flutter';
  static const String userData = 'userData';

  /// Key used to store last active user id in local DB.
  static const String activeUserIdKey = 'activeUserId';

  /// Prefix for per-conversation composer drafts in the local user box.
  static const String draftKeyPrefix = 'draft_';

  /// Prefix for thread composer drafts: `threadDraft_<conversationId>_<rootId>`.
  static const String threadDraftKeyPrefix = 'threadDraft_';

  /// Prefix for the saved soft-keyboard height: `keyboardHeight_<orientation>`.
  static const String keyboardHeightKeyPrefix = 'keyboardHeight_';
  static const String user = 'user';
  static const String controllerTag = 'ism-chat-page';

  /// Protocol / sentinel values — always English (not UI copy).
  static const String broadcast = 'broadcast';
  static const String defaultString = 'Default';
  static const String gif = 'GIF';
  static const String sticker = 'Sticker';
  static const String contact = 'Contact';

  static String get chats => IsmChatL10n.get('chats');
  static String get you => IsmChatL10n.get('you');
  static String get all => IsmChatL10n.get('all');
  static String get noConversation => IsmChatL10n.get('noConversation');
  static String get noMatch => IsmChatL10n.get('noMatch');
  static String get noMessages => IsmChatL10n.get('noMessages');
  static String get noInternet => IsmChatL10n.get('noInternet');
  static String get errorLoadingPreview =>
      IsmChatL10n.get('errorLoadingPreview');
  static String get fetchingPreview => IsmChatL10n.get('fetchingPreview');
  static String get errorLoadingImage => IsmChatL10n.get('errorLoadingImage');
  static String get typing => IsmChatL10n.get('typing');
  static String get draft => IsmChatL10n.get('draft');
  static String get online => IsmChatL10n.get('online');
  static String get lastSeen => IsmChatL10n.get('lastSeen');
  static String get today => IsmChatL10n.get('today');
  static String get yesterday => IsmChatL10n.get('yesterday');

  /// Deprecated typo alias — use [yesterday].
  @Deprecated('Use yesterday')
  static String get yestarday => yesterday;
  static String get at => IsmChatL10n.get('at');
  static String get on => IsmChatL10n.get('on');
  static String get okay => IsmChatL10n.get('okay');
  static String get change => IsmChatL10n.get('change');
  static String get blockUser => IsmChatL10n.get('blockUser');
  static String get unBlockUser => IsmChatL10n.get('unBlockUser');
  static String get blockedUsers => IsmChatL10n.get('blockedUsers');
  static String get broadcastList => IsmChatL10n.get('broadcastList');
  static String get broadcastinfo => IsmChatL10n.get('broadcastinfo');
  static String get eligibleMembers => IsmChatL10n.get('eligibleMembers');
  static String get observer => IsmChatL10n.get('observer');
  static String get boradcastMessge => IsmChatL10n.get('boradcastMessge');
  static String get newBroadCast => IsmChatL10n.get('newBroadCast');
  static String get clearChat => IsmChatL10n.get('clearChat');
  static String get markAsUnread => IsmChatL10n.get('markAsUnread');
  static String get clearAllMessages => IsmChatL10n.get('clearAllMessages');
  static String get chatClearedSuccessfully =>
      IsmChatL10n.get('chatClearedSuccessfully');
  static String get wallpaper => IsmChatL10n.get('wallpaper');
  static String get hintText => IsmChatL10n.get('hintText');
  static String get search => IsmChatL10n.get('search');
  static String get newGroup => IsmChatL10n.get('newGroup');
  static String get publicConversation => IsmChatL10n.get('publicConversation');
  static String get openConversation => IsmChatL10n.get('openConversation');
  static String get groupConversation => IsmChatL10n.get('groupConversation');
  static String get otherConversation => IsmChatL10n.get('otherConversation');
  static String get conversation => IsmChatL10n.get('conversation');
  static String get newCommunity => IsmChatL10n.get('newCommunity');
  static String get logout => IsmChatL10n.get('logout');
  static String get startConversation => IsmChatL10n.get('startConversation');
  static String get changeGroupTitle => IsmChatL10n.get('changeGroupTitle');
  static String get changeGroupPhoto => IsmChatL10n.get('changeGroupPhoto');
  static String get deleteAllMessage => IsmChatL10n.get('deleteAllMessage');
  static String get deleteThiGroup => IsmChatL10n.get('deleteThiGroup');
  static String get enterNewGroupTitle => IsmChatL10n.get('enterNewGroupTitle');
  static String get chooseNewGroupProfile =>
      IsmChatL10n.get('chooseNewGroupProfile');
  static String get cancel => IsmChatL10n.get('cancel');
  static String get doWantBlckUser => IsmChatL10n.get('doWantBlckUser');
  static String get doWantUnBlckUser => IsmChatL10n.get('doWantUnBlckUser');
  static String get youBlockUser => IsmChatL10n.get('youBlockUser');
  static String get youareBlocked => IsmChatL10n.get('youareBlocked');
  static String get cannotBlock => IsmChatL10n.get('cannotBlock');
  static String get cannotBlockWhenAlreadyBlocked =>
      IsmChatL10n.get('cannotBlockWhenAlreadyBlocked');
  static String get broadcastAlert => IsmChatL10n.get('broadcastAlert');
  static String get micePermission => IsmChatL10n.get('micePermission');
  static String get micePermissionBlock =>
      IsmChatL10n.get('micePermissionBlock');
  static String get cameraPermissionBlock =>
      IsmChatL10n.get('cameraPermissionBlock');
  static String get contactsPermissionBlockedTitle =>
      IsmChatL10n.get('contactsPermissionBlockedTitle');
  static String get contactsPermissionBlockedMessage =>
      IsmChatL10n.get('contactsPermissionBlockedMessage');
  static String get openSettings => IsmChatL10n.get('openSettings');
  static String get block => IsmChatL10n.get('block');
  static String get unblock => IsmChatL10n.get('unblock');
  static String get blocked => IsmChatL10n.get('blocked');
  static String get unBlockedSuccessfully =>
      IsmChatL10n.get('unBlockedSuccessfully');
  static String get blockedSuccessfully =>
      IsmChatL10n.get('blockedSuccessfully');
  static String get noBlockedUsers => IsmChatL10n.get('noBlockedUsers');
  static String get boradcastNotFound => IsmChatL10n.get('boradcastNotFound');
  static String get deleteMessage => IsmChatL10n.get('deleteMessage');
  static String get deleteMessages => IsmChatL10n.get('deleteMessages');
  static String get deleteForEvery => IsmChatL10n.get('deleteForEvery');
  static String get deleteForMe => IsmChatL10n.get('deleteForMe');
  static String get deleteFromUser => IsmChatL10n.get('deleteFromUser');
  static String get delete => IsmChatL10n.get('delete');
  static String get details => IsmChatL10n.get('details');
  static String get save => IsmChatL10n.get('save');
  static String get share => IsmChatL10n.get('share');
  static String get more => IsmChatL10n.get('more');
  static String get archive => IsmChatL10n.get('archive');
  static String get pin => IsmChatL10n.get('pin');
  static String get unpin => IsmChatL10n.get('unpin');

  /// Screen-reader label of the pin icon on a pinned conversation.
  static String get pinned => IsmChatL10n.get('pinned');
  static String get pinConversationFailed =>
      IsmChatL10n.get('pinConversationFailed');
  static String get unpinConversationFailed =>
      IsmChatL10n.get('unpinConversationFailed');

  /// Chat-list subtitle when [lastMessageDetails.action] is
  /// `conversationPinned`. Kept next to other pin strings for reuse.
  static String get youPinnedConversation =>
      IsmChatL10n.get('youPinnedConversation');

  /// Chat-list subtitle when [lastMessageDetails.action] is
  /// `conversationUnpinned`.
  static String get youUnpinnedConversation =>
      IsmChatL10n.get('youUnpinnedConversation');
  static String get deleteChat => IsmChatL10n.get('deleteChat');
  static String get deleteGroup => IsmChatL10n.get('deleteGroup');
  static String get createGroupAlert => IsmChatL10n.get('createGroupAlert');
  static String get youCreatedGroup => IsmChatL10n.get('youCreatedGroup');
  static String get admin => IsmChatL10n.get('admin');
  static String get add => IsmChatL10n.get('add');
  static String get contactAppear => IsmChatL10n.get('contactAppear');
  static String get participants => IsmChatL10n.get('participants');
  static String get exitGroup => IsmChatL10n.get('exitGroup');
  static String get leaveGroup => IsmChatL10n.get('leaveGroup');
  static String get leaveAndDeleteForMe => IsmChatL10n.get('leaveAndDeleteForMe');
  static String get youLeftTheGroup => IsmChatL10n.get('youLeftTheGroup');

  static String memberLeftTheGroup(String name) =>
      IsmChatL10n.get('memberLeftTheGroup').replaceAll('{name}', name);

  static String get youJoinedTheGroup => IsmChatL10n.get('youJoinedTheGroup');

  static String memberJoinedTheGroup(String name) =>
      IsmChatL10n.get('memberJoinedTheGroup').replaceAll('{name}', name);

  static String addedMembersToGroup({
    required String initiator,
    required String members,
  }) =>
      IsmChatL10n.get('addedMembersToGroup')
          .replaceAll('{initiator}', initiator)
          .replaceAll('{members}', members);

  static String youWereAddedToGroupBy(String initiator) =>
      IsmChatL10n.get('youWereAddedToGroupBy')
          .replaceAll('{initiator}', initiator);
  static String get createdOn => IsmChatL10n.get('createdOn');
  static String get by => IsmChatL10n.get('by');
  static String get noMedia => IsmChatL10n.get('noMedia');
  static String get noDocs => IsmChatL10n.get('noDocs');
  static String get noLinks => IsmChatL10n.get('noLinks');
  static String get media => IsmChatL10n.get('media');
  static String get addParticioants => IsmChatL10n.get('addParticioants');
  static String get addDescription => IsmChatL10n.get('addDescription');
  static String get groupInfo => IsmChatL10n.get('groupInfo');
  static String get profileInfo => IsmChatL10n.get('profileInfo');
  static String get muteNotifications => IsmChatL10n.get('muteNotifications');
  static String get edit => IsmChatL10n.get('edit');
  static String get areYouSure => IsmChatL10n.get('areYouSure');
  static String get assignAdmin => IsmChatL10n.get('assignAdmin');
  static String get exit => IsmChatL10n.get('exit');
  static String get tapInfo => IsmChatL10n.get('tapInfo');
  static String get removeReaction => IsmChatL10n.get('removeReaction');
  static String get alreadyAddedReaction =>
      IsmChatL10n.get('alreadyAddedReaction');
  static String reactedNotification(String name) =>
      IsmChatL10n.get('reactedNotification').replaceAll('{name}', name);
  static String get someone => IsmChatL10n.get('someone');
  static String get remove => IsmChatL10n.get('remove');
  static String get youAreOnlyAdmin => IsmChatL10n.get('youAreOnlyAdmin');
  static String get contactInfo => IsmChatL10n.get('contactInfo');
  static String get info => IsmChatL10n.get('info');
  static String get userInfo => IsmChatL10n.get('userInfo');
  static String get loremIpsum => IsmChatL10n.get('loremIpsum');
  static String get demoDate => IsmChatL10n.get('demoDate');
  static String get mediaLinks => IsmChatL10n.get('mediaLinks');
  static String get mediaLinksAndDocs => IsmChatL10n.get('mediaLinksAndDocs');
  static String get links => IsmChatL10n.get('links');
  static String get docs => IsmChatL10n.get('docs');
  static String get readby => IsmChatL10n.get('readby');
  static String get playedby => IsmChatL10n.get('playedby');
  static String get deliveredTo => IsmChatL10n.get('deliveredTo');
  static String get read => IsmChatL10n.get('read');
  static String get delivered => IsmChatL10n.get('delivered');
  static String get played => IsmChatL10n.get('played');
  static String get deletedMessage => IsmChatL10n.get('deletedMessage');
  static String get wasDeletedMessage => IsmChatL10n.get('wasDeletedMessage');
  static String get noDataFound => IsmChatL10n.get('noDataFound');
  static String get noUserFound => IsmChatL10n.get('noUserFound');
  static String get noMessageFound => IsmChatL10n.get('noMessageFound');
  static String get noSearch => IsmChatL10n.get('noSearch');
  static String get noConversationFound =>
      IsmChatL10n.get('noConversationFound');

  /// Empty state when conversation / chat search has no matches.
  static String get noResultsFound => IsmChatL10n.get('noResultsFound');
  static String get forwarded => IsmChatL10n.get('forwarded');
  static String get logoutMessage => IsmChatL10n.get('logoutMessage');
  static String get removeGroupMessage => IsmChatL10n.get('removeGroupMessage');
  static String get leftGroupMessage => IsmChatL10n.get('leftGroupMessage');
  static String get userDeleteMessage => IsmChatL10n.get('userDeleteMessage');
  static String get gallery => IsmChatL10n.get('gallery');
  static String get camera => IsmChatL10n.get('camera');
  static String get message => IsmChatL10n.get('message');
  static String get signOut => IsmChatL10n.get('signOut');
  static String get searchUser => IsmChatL10n.get('searchUser');
  static String get searchChat => IsmChatL10n.get('searchChat');
  static String get globalSearch => IsmChatL10n.get('globalSearch');
  static String get messages => IsmChatL10n.get('messages');
  static String get people => IsmChatL10n.get('people');
  static String get newString => IsmChatL10n.get('newString');
  static String get newConversation => IsmChatL10n.get('newConversation');
  static String get newContact => IsmChatL10n.get('newContact');
  static String get photos => IsmChatL10n.get('photos');
  static String get colors => IsmChatL10n.get('colors');
  static String get removeWallpaper => IsmChatL10n.get('removeWallpaper');
  static String get myPhotos => IsmChatL10n.get('myPhotos');
  static String get addYourName => IsmChatL10n.get('addYourName');
  static String get addYourEmail => IsmChatL10n.get('addYourEmail');
  static String get dial => IsmChatL10n.get('dial');
  static String get addToContact => IsmChatL10n.get('addToContact');
  static String get noContact => IsmChatL10n.get('noContact');
  static String get downloadingMedia => IsmChatL10n.get('downloadingMedia');
  static String get thisPhoneNumberNotonChat =>
      IsmChatL10n.get('thisPhoneNumberNotonChat');
  static String get location => IsmChatL10n.get('location');
  static String get image => IsmChatL10n.get('image');
  static String get audio => IsmChatL10n.get('audio');
  static String get video => IsmChatL10n.get('video');
  static String get document => IsmChatL10n.get('document');

  /// Localized "Contact" label for UI (attachment tile). [contact] stays the
  /// untranslated message body used for comparisons.
  static String get contactLabel => IsmChatL10n.get('contact');
  static String get addCaption => IsmChatL10n.get('addCaption');
  static String get sentContact => IsmChatL10n.get('sentContact');

  /// Title of a Plain Text (code block) message, its bubble and viewer.
  static String get plainText => IsmChatL10n.get('plainText');
  static String get plainTextLineSingular =>
      IsmChatL10n.get('plainTextLineSingular');
  static String get plainTextLinePlural =>
      IsmChatL10n.get('plainTextLinePlural');

  /// `17 lines` / `1 line`, localized. Plain Text bubble subtitle.
  static String plainTextLineCount(int count) =>
      '$count ${count == 1 ? plainTextLineSingular : plainTextLinePlural}';

  /// `Plain Text · 17 lines`, conversation list preview; just `Plain Text`
  /// when the block is empty.
  static String plainTextListPreview(int count) =>
      count > 0 ? '$plainText · ${plainTextLineCount(count)}' : plainText;
  static String get plainTextCopied => IsmChatL10n.get('plainTextCopied');
  static String get sentLocation => IsmChatL10n.get('sentLocation');
  static String get sentImage => IsmChatL10n.get('sentImage');
  static String get imagesAndVideos => IsmChatL10n.get('imagesAndVideos');
  static String get sentGif => IsmChatL10n.get('sentGif');
  static String get sentSticker => IsmChatL10n.get('sentSticker');
  static String get searchGifs => IsmChatL10n.get('searchGifs');
  static String get searchStickers => IsmChatL10n.get('searchStickers');
  static String get giphyAttribution => IsmChatL10n.get('giphyAttribution');
  static String get sentVideo => IsmChatL10n.get('sentVideo');
  static String get sentDoc => IsmChatL10n.get('sentDoc');
  static String get sentAudio => IsmChatL10n.get('sentAudio');
  static String get messageInfo => IsmChatL10n.get('messageInfo');
  static String get inviteToChat => IsmChatL10n.get('inviteToChat');
  static String get youCanNotSend => IsmChatL10n.get('youCanNotSend');
  static String get maxPickerAttachmentsReached =>
      IsmChatL10n.get('maxPickerAttachmentsReached');
  static String get aboutMe => IsmChatL10n.get('aboutMe');
  static String get recipients => IsmChatL10n.get('recipients');
  static String get addrecipient => IsmChatL10n.get('addrecipient');
  static String get deletedUser => IsmChatL10n.get('deletedUser');

  // Self chat — [IsmChatConversationProperties.enableSelfChat]
  static String get messageYourself => IsmChatL10n.get('messageYourself');
  static String get messageYourselfAction =>
      IsmChatL10n.get('messageYourselfAction');
  static String get selfChatYouSuffix => IsmChatL10n.get('selfChatYouSuffix');
  static String get exitGroupBody => IsmChatL10n.get('exitGroupBody');
  static String get focusMenuInfo => IsmChatL10n.get('focusMenuInfo');
  static String get focusMenuCopy => IsmChatL10n.get('focusMenuCopy');
  static String get focusMenuSelectMessage =>
      IsmChatL10n.get('focusMenuSelectMessage');
  static String get focusMenuReply => IsmChatL10n.get('focusMenuReply');
  static String get focusMenuForward => IsmChatL10n.get('focusMenuForward');
  static String get focusMenuEdit => IsmChatL10n.get('focusMenuEdit');
  static String get focusMenuMarkUnread =>
      IsmChatL10n.get('focusMenuMarkUnread');
  static String get markUnreadFailed => IsmChatL10n.get('markUnreadFailed');
  static String get editingMessage => IsmChatL10n.get('editingMessage');
  static String get messageEdited => IsmChatL10n.get('messageEdited');
  static String get editMessageFailed => IsmChatL10n.get('editMessageFailed');

  // ------------------------- Slack-style threads -------------------------
  // Only reachable while [IsmChatConfig.threadsEnabled] is true.

  /// Title of [IsmChatThreadView].
  static String get threadTitle => IsmChatL10n.get('threadTitle');

  /// Label for the threads on/off switch ([IsmChatThreadsToggleTile]).
  static String get threadsLabel => IsmChatL10n.get('threadsLabel');
  static String get threadsToggleSubtitle =>
      IsmChatL10n.get('threadsToggleSubtitle');

  /// "Reply in thread" focus-menu action.
  static String get replyInThread => IsmChatL10n.get('replyInThread');

  /// Focus menu on also-sent thread replies (opens the thread panel).
  static String get viewThread => IsmChatL10n.get('viewThread');

  /// Grey prefix in the channel **replied to a thread: …** line (subject follows).
  static String get repliedToThreadPrefix =>
      IsmChatL10n.get('repliedToThreadPrefix');

  /// Parent row missing from the channel list when building thread context.
  static String get threadContextSubjectFallback =>
      IsmChatL10n.get('threadContextSubjectFallback');

  /// Singular / plural noun used by [threadReplyCountLabel].
  static String get threadReplySingular =>
      IsmChatL10n.get('threadReplySingular');
  static String get threadReplyPlural => IsmChatL10n.get('threadReplyPlural');

  /// `3 replies` / `1 reply`, localized. Used by the root-message footer.
  static String threadReplyCountLabel(int count) =>
      '$count ${count == 1 ? threadReplySingular : threadReplyPlural}';

  /// `3 unread messages` / `1 unread message`: the divider above the first
  /// message that was unread when the chat opened.
  static String unreadMessagesLabel(int count) =>
      '$count ${IsmChatL10n.get(count == 1 ? 'unreadMessageSingular' : 'unreadMessagePlural')}';

  static String get threadNoReplies => IsmChatL10n.get('threadNoReplies');
  static String get threadAlsoSendToChannel =>
      IsmChatL10n.get('threadAlsoSendToChannel');

  /// Thread composer checkbox in a 1:1 chat (Slack: "Also send as direct message").
  static String get threadAlsoSendAsDirectMessage =>
      IsmChatL10n.get('threadAlsoSendAsDirectMessage');

  /// Thread composer checkbox in a group chat.
  static String get threadAlsoSendToGroup =>
      IsmChatL10n.get('threadAlsoSendToGroup');

  /// Line above an also-sent reply in the thread panel.
  static String get threadAlsoSentToConversation =>
      IsmChatL10n.get('threadAlsoSentToConversation');
  static String get threadReplyHint => IsmChatL10n.get('threadReplyHint');

  /// Shown when the server rejects deleting a root that still has replies
  /// (`errorCode: 4`).
  static String get threadRootDeleteBlocked =>
      IsmChatL10n.get('threadRootDeleteBlocked');
  static String get threadLoadFailed => IsmChatL10n.get('threadLoadFailed');
  static String get threadSendFailed => IsmChatL10n.get('threadSendFailed');

  /// Retry button in the thread panel's error state.
  static String get threadRetry => IsmChatL10n.get('threadRetry');

  /// User-facing HTTP / gateway failures ([IsmChatResponseModel.userFacingApiErrorMessage]).
  static String get errorGeneric => IsmChatL10n.get('errorGeneric');
  static String get errorServerUnavailable =>
      IsmChatL10n.get('errorServerUnavailable');
  static String get errorServiceUnavailable =>
      IsmChatL10n.get('errorServiceUnavailable');
  static String get errorRequestTimeout =>
      IsmChatL10n.get('errorRequestTimeout');
  static String get mentionEveryoneHint =>
      IsmChatL10n.get('mentionEveryoneHint');
  static String get deleteForEveryoneFailed =>
      IsmChatL10n.get('deleteForEveryoneFailed');
  static String get deleteForMeFailed => IsmChatL10n.get('deleteForMeFailed');
  static String get deleteRetryFailed => IsmChatL10n.get('deleteRetryFailed');

  /// Shown when a thread reply could not reach the server and was queued for
  /// retry (offline send).
  static String get threadReplyQueued => IsmChatL10n.get('threadReplyQueued');
  static String get sameNameUploadTitle => IsmChatL10n.get('sameNameUploadTitle');
  static String get reshareOlderFile => IsmChatL10n.get('reshareOlderFile');
  static String get uploadACopy => IsmChatL10n.get('uploadACopy');

  // In-chat secondary screens (media, info, pickers, wallpaper).
  static String get mediaEmptyHint => IsmChatL10n.get('mediaEmptyHint');
  static String get linksEmptyHint => IsmChatL10n.get('linksEmptyHint');
  static String get docsEmptyHint => IsmChatL10n.get('docsEmptyHint');

  /// "3 of 12" under the sender in the media viewer.
  static String mediaCounter(int current, int total) =>
      IsmChatL10n.get('mediaCounter')
          .replaceAll('{current}', '$current')
          .replaceAll('{total}', '$total');
  static String get saveMedia => IsmChatL10n.get('saveMedia');
  static String get deleteMedia => IsmChatL10n.get('deleteMedia');
  static String get searchMessagesHint => IsmChatL10n.get('searchMessagesHint');
  static String get searchMessagesEmptyHint =>
      IsmChatL10n.get('searchMessagesEmptyHint');
  /// In-chat search match bar: "2 of 5 matches" ([total] may be "20+").
  /// Chat header subtitle for a large group, e.g. "You, Rasika, Mahi and
  /// others".
  static String groupMembersAndOthers(String names) =>
      IsmChatL10n.get('groupMembersAndOthers').replaceAll('{names}', names);
  static String searchMatchesCount(int current, String total) =>
      IsmChatL10n.get('searchMatchesCount')
          .replaceAll('{current}', '$current')
          .replaceAll('{total}', total);
  static String get searchNoResults => IsmChatL10n.get('searchNoResults');
  static String get searching => IsmChatL10n.get('searching');
  static String get searchOlderMatch => IsmChatL10n.get('searchOlderMatch');
  static String get searchNewerMatch => IsmChatL10n.get('searchNewerMatch');
  static String get closeSearch => IsmChatL10n.get('closeSearch');
  static String get searchParticipantsHint =>
      IsmChatL10n.get('searchParticipantsHint');
  static String get seeAll => IsmChatL10n.get('seeAll');
  static String get searchMembers => IsmChatL10n.get('searchMembers');
  static String get noMembersFound => IsmChatL10n.get('noMembersFound');
  static String get membersLoadFailed => IsmChatL10n.get('membersLoadFailed');
  static String get sms => IsmChatL10n.get('sms');
  static String get call => IsmChatL10n.get('call');
  static String get viewInfo => IsmChatL10n.get('viewInfo');
  static String get makeAdmin => IsmChatL10n.get('makeAdmin');
  static String get revokeAdmin => IsmChatL10n.get('revokeAdmin');
  static String get removeFromGroup => IsmChatL10n.get('removeFromGroup');

  static String removeFromGroupConfirm({
    required String name,
    required String group,
  }) =>
      IsmChatL10n.get('removeFromGroupConfirm')
          .replaceAll('{name}', name)
          .replaceAll('{group}', group);
  static String get sendLocation => IsmChatL10n.get('sendLocation');
  static String get sendCurrentLocation =>
      IsmChatL10n.get('sendCurrentLocation');
  static String get nearbyPlaces => IsmChatL10n.get('nearbyPlaces');
  static String get preview => IsmChatL10n.get('preview');
  static String get setWallpaper => IsmChatL10n.get('setWallpaper');
  static String get wallpaperSampleIncoming =>
      IsmChatL10n.get('wallpaperSampleIncoming');
  static String get wallpaperSampleOutgoing =>
      IsmChatL10n.get('wallpaperSampleOutgoing');
  static String get done => IsmChatL10n.get('done');
  static String get cameraHint => IsmChatL10n.get('cameraHint');
  static String get groupLabel => IsmChatL10n.get('groupLabel');
  static String get contactsToSend => IsmChatL10n.get('contactsToSend');
  static String get forwardTo => IsmChatL10n.get('forwardTo');

  // ---- Popups / confirmations ----
  static String get gotIt => IsmChatL10n.get('gotIt');
  static String get tryAgain => IsmChatL10n.get('tryAgain');
  static String get errorTitle => IsmChatL10n.get('errorTitle');
  static String get clearChatBody => IsmChatL10n.get('clearChatBody');
  static String get deleteChatTitle => IsmChatL10n.get('deleteChatTitle');
  static String get deleteChatBody => IsmChatL10n.get('deleteChatBody');
  static String get deleteGroupBody => IsmChatL10n.get('deleteGroupBody');
  static String get deleteMessageOwnBody =>
      IsmChatL10n.get('deleteMessageOwnBody');
  static String get deleteMessageOtherBody =>
      IsmChatL10n.get('deleteMessageOtherBody');
  static String get blockUserBody => IsmChatL10n.get('blockUserBody');
  static String get unblockUserBody => IsmChatL10n.get('unblockUserBody');
  static String get youBlockedContactTitle =>
      IsmChatL10n.get('youBlockedContactTitle');
  static String get youBlockedContactBody =>
      IsmChatL10n.get('youBlockedContactBody');
  static String get cannotMessageBody => IsmChatL10n.get('cannotMessageBody');
  static String get onlyAdminTitle => IsmChatL10n.get('onlyAdminTitle');
  static String get removeFromGroupBody =>
      IsmChatL10n.get('removeFromGroupBody');
  static String get makeAdminBody => IsmChatL10n.get('makeAdminBody');
  static String get makeAdminAction => IsmChatL10n.get('makeAdminAction');
  static String get revokeAdminBody => IsmChatL10n.get('revokeAdminBody');
  static String get revokeAdminAction => IsmChatL10n.get('revokeAdminAction');
  static String get adminRoleUpdateFailed =>
      IsmChatL10n.get('adminRoleUpdateFailed');
  static String get micePermissionBody => IsmChatL10n.get('micePermissionBody');
  static String get micePermissionBlockBody =>
      IsmChatL10n.get('micePermissionBlockBody');
  static String get cameraPermissionBlockBody =>
      IsmChatL10n.get('cameraPermissionBlockBody');
  static String get cameraPermissionSettingsBody =>
      IsmChatL10n.get('cameraPermissionSettingsBody');
  static String get micePermissionSettingsBody =>
      IsmChatL10n.get('micePermissionSettingsBody');
  static String get cameraOpenFailed => IsmChatL10n.get('cameraOpenFailed');
  static String get storageFullTitle => IsmChatL10n.get('storageFullTitle');
  static String get storageFullBody => IsmChatL10n.get('storageFullBody');
  static String get manageStorage => IsmChatL10n.get('manageStorage');
  static String get fileTooLargeTitle => IsmChatL10n.get('fileTooLargeTitle');
  static String get voiceRecordingUnsupported =>
      IsmChatL10n.get('voiceRecordingUnsupported');
  static String get logoutTitle => IsmChatL10n.get('logoutTitle');
  static String get createGroupAlertTitle =>
      IsmChatL10n.get('createGroupAlertTitle');
  static String deleteMessageFromUser(String name) =>
      IsmChatL10n.get('deleteMessageFromUser').replaceAll('{name}', name);
  static String deleteNMessages(int count) =>
      IsmChatL10n.get('deleteNMessages').replaceAll('{count}', '$count');
  static String nSelected(int count) =>
      IsmChatL10n.get('messagesSelected').replaceAll('{count}', '$count');
  static String exitGroupTitle(String group) =>
      IsmChatL10n.get('exitGroupTitle').replaceAll('{group}', group);
  static String makeAdminConfirm(String name) =>
      IsmChatL10n.get('makeAdminConfirm').replaceAll('{name}', name);
  static String revokeAdminConfirm(String name) =>
      IsmChatL10n.get('revokeAdminConfirm').replaceAll('{name}', name);
  static String makeAdminFailed(String name) =>
      IsmChatL10n.get('makeAdminFailed').replaceAll('{name}', name);
  static String revokeAdminFailed(String name) =>
      IsmChatL10n.get('revokeAdminFailed').replaceAll('{name}', name);
  static String makeAdminSuccess(String name) =>
      IsmChatL10n.get('makeAdminSuccess').replaceAll('{name}', name);
  static String revokeAdminSuccess(String name) =>
      IsmChatL10n.get('revokeAdminSuccess').replaceAll('{name}', name);
  /// "File too large" body; [limit] is a formatted size, null → generic copy.
  static String fileTooLargeBody(String? limit) => limit == null
      ? IsmChatL10n.get('fileTooLargeBodyNoLimit')
      : IsmChatL10n.get('fileTooLargeBody').replaceAll('{limit}', limit);
  // Inline attachment gallery (AttachmentConfig.showInlineGallery).
  static String get albums => IsmChatL10n.get('albums');
  static String get galleryManageAccess =>
      IsmChatL10n.get('galleryManageAccess');
  static String get galleryLimitedAccess =>
      IsmChatL10n.get('galleryLimitedAccess');
  static String get galleryEmpty => IsmChatL10n.get('galleryEmpty');
  static String get galleryClose => IsmChatL10n.get('galleryClose');
  static String get galleryBack => IsmChatL10n.get('galleryBack');
  static String get gallerySend => IsmChatL10n.get('gallerySend');
  static String get gallerySelect => IsmChatL10n.get('gallerySelect');
  static String gallerySelectedCount(int count) =>
      IsmChatL10n.get('gallerySelectedCount').replaceAll('{count}', '$count');
  static String galleryAlbumItems(int count) =>
      IsmChatL10n.get('galleryAlbumItems').replaceAll('{count}', '$count');
  static String get groupType => IsmChatL10n.get('groupType');
  static String get groupTypeAbout => IsmChatL10n.get('groupTypeAbout');
  static String get groupTypePrivate => IsmChatL10n.get('groupTypePrivate');
  static String get groupTypePublic => IsmChatL10n.get('groupTypePublic');
  static String get groupTypePrivateInfo =>
      IsmChatL10n.get('groupTypePrivateInfo');
  static String get groupTypePublicInfo =>
      IsmChatL10n.get('groupTypePublicInfo');
  static String get makePrivate => IsmChatL10n.get('makePrivate');
  static String get makePrivateTitle => IsmChatL10n.get('makePrivateTitle');
  static String get makePrivateBody => IsmChatL10n.get('makePrivateBody');
  static String get makePublic => IsmChatL10n.get('makePublic');
  static String get makePublicTitle => IsmChatL10n.get('makePublicTitle');
  static String get makePublicBody => IsmChatL10n.get('makePublicBody');
  static String get groupTypeChanged => IsmChatL10n.get('groupTypeChanged');
  static String get groupTypeFailed => IsmChatL10n.get('groupTypeFailed');
  static String get rejoinGroupTitle => IsmChatL10n.get('rejoinGroupTitle');
  static String get rejoinGroupBody => IsmChatL10n.get('rejoinGroupBody');
  static String get joinGroup => IsmChatL10n.get('joinGroup');
  static String get joiningGroup => IsmChatL10n.get('joiningGroup');
  static String get joinGroupFailed => IsmChatL10n.get('joinGroupFailed');
}
