part of '../chat_page_controller.dart';

// coverage:ignore-file
// Unreachable under VM tests: UI, platform plugins, or MQTT broker I/O.
mixin IsmChatPageVariablesMixin on GetxController {
  /// Gets the controller instance.
  ///
  /// This getter attempts to use the current instance (this) first,
  /// and falls back to GetX lookup if needed. This prevents errors
  /// when the controller is accessed before it's fully registered in GetX.
  // ignore: unused_element
  IsmChatPageController get _controller {
    // If this is already an IsmChatPageController, use it directly
    // This prevents the "controller not found" error during initialization
    if (this is IsmChatPageController) {
      return this as IsmChatPageController;
    }
    // Fallback to GetX lookup for cases where mixin might be used elsewhere
    return IsmChatUtility.chatPageController;
  }

  var messageFocusNode = FocusNode();

  var mediaFocusNode = FocusNode();

  /// Highlights picked `@mentions` while typing (same style as bubbles).
  late TextEditingController chatInputController =
      IsmChatMentionTextEditingController(
    membersProvider: () => mentionableMembers,
  );

  /// Users that can be `@mentioned` here when [IsmChatFeature.mentionMember]
  /// is on: group members in a group, the opponent in a one-to-one, nobody in
  /// a self chat or broadcast. Never the signed-in user. Shared by the
  /// composer, the media caption fields and outgoing mention resolution.
  List<UserDetails> get mentionableMembers =>
      IsmChatProperties.chatPageProperties.features
              .contains(IsmChatFeature.mentionMember)
          ? mentionCandidatesForConversation(conversation, groupMembers)
          : const <UserDetails>[];

  var groupTitleController = TextEditingController();

  var messagesScrollController = AutoScrollController(
    suggestedRowHeight: 72,
  );

  var searchMessageScrollController = ScrollController();

  /// Guard against re-attaching the same listeners on every [startInit].
  ///
  /// The chat page controller is reused across reopen flows, so repeated
  /// initialization without this can register duplicate scroll listeners.
  var hasAttachedMessagesScrollListener = false;

  /// Same guard as [hasAttachedMessagesScrollListener] for search results.
  var hasAttachedSearchScrollListener = false;

  /// Conversation id for which a one-shot post-open older prefetch already ran.
  var postOpenOlderPrefetchConversationId = '';

  /// Server-side offset (from newest) of the oldest page fetched so far,
  /// counted in raw API rows. `null` until the first fetch of this chat.
  int? olderPagingRawSkip;

  /// Newest real `sentAt` when [olderPagingRawSkip] was last set. Local rows
  /// newer than this arrived later (MQTT / sends) and shift server offsets.
  int olderPagingAnchorSentAt = 0;

  /// Set once a page comes back short; stops further older-page requests.
  var hasReachedOldestMessage = false;

  /// Clears paging state when a chat (re)opens.
  void resetOlderMessagesPaging() {
    olderPagingRawSkip = null;
    olderPagingAnchorSentAt = 0;
    hasReachedOldestMessage = false;
    postOpenOlderPrefetchConversationId = '';
  }

  /// Media caption field (gallery, camera, web preview) and other one-off
  /// inputs. Highlights picked `@mentions` like [chatInputController].
  late final TextEditingController textEditingController =
      IsmChatMentionTextEditingController(
    membersProvider: () => mentionableMembers,
  );

  final participnatsEditingController = TextEditingController();

  var pageController = PageController();

  var noises = <int, Widget>{};
  var memoryImage = <int, MemoryImage>{};
  var globalKeys = <int, GlobalKey>{};

  final Rx<IsmChatConversationModel?> _conversation =
      Rx<IsmChatConversationModel?>(null);
  IsmChatConversationModel? get conversation => _conversation.value;
  set conversation(IsmChatConversationModel? value) =>
      _conversation.value = value;

  final RxBool _isMessageSent = false.obs;
  bool get isMessageSent => _isMessageSent.value;
  set isMessageSent(bool value) {
    _isMessageSent.value = value;
  }

  final RxBool _isRecordPlay = true.obs;
  bool get isRecordPlay => _isRecordPlay.value;
  set isRecordPlay(bool value) {
    _isRecordPlay.value = value;
  }

  final RxBool _showEmojiBoard = false.obs;
  bool get showEmojiBoard => _showEmojiBoard.value;
  set showEmojiBoard(bool value) => _showEmojiBoard.value = value;

  final Rx<IsmChatEmojiBoardTab> _emojiBoardTab =
      IsmChatEmojiBoardTab.emoji.obs;
  IsmChatEmojiBoardTab get emojiBoardTab => _emojiBoardTab.value;
  set emojiBoardTab(IsmChatEmojiBoardTab value) => _emojiBoardTab.value = value;

  /// Web attachment overlay (paperclip menu on wide layouts). Mobile uses
  /// [showAttachmentBoard].
  final RxBool _showAttachment = false.obs;
  bool get showAttachment => _showAttachment.value;
  set showAttachment(bool value) => _showAttachment.value = value;

  /// Inline keyboard-height attachment panel below the mobile composer
  /// ([IsmChatAttachmentBoard]). Mutually exclusive with [showEmojiBoard].
  final RxBool _showAttachmentBoard = false.obs;
  bool get showAttachmentBoard => _showAttachmentBoard.value;
  set showAttachmentBoard(bool value) => _showAttachmentBoard.value = value;

  /// True while the emoji or attachment panel occupies the keyboard area.
  bool get isComposerPanelOpen => showEmojiBoard || showAttachmentBoard;

  final RxBool _isMessagesLoading = true.obs;
  bool get isMessagesLoading => _isMessagesLoading.value;

  /// Skip no-op writes and defer during build. Stacked [IsmChatPageView]
  /// routes share this controller; a GetX listener calling `setState` while
  /// Navigator is inflating the new route throws
  /// `setState() or markNeedsBuild() called during build`.
  set isMessagesLoading(bool value) {
    if (_isMessagesLoading.value == value) {
      return;
    }
    IsmChatUtility.notifyRxSafely(() {
      if (_isMessagesLoading.value == value) {
        return;
      }
      _isMessagesLoading.value = value;
    });
  }

  final _messages = <IsmChatMessageModel>[].obs;
  List<IsmChatMessageModel> get messages => _messages;
  set messages(List<IsmChatMessageModel> value) => _messages.value = value;

  /// Where the next send should land while the user composes inside a thread.
  ///
  /// `null` (the default, and always with threads off) means "the channel",
  /// which is the behaviour every send path has always had. The thread panel
  /// sets this before it opens the attachment sheet / camera / recorder, so
  /// the existing media, audio, document, location and contact pipelines post
  /// a thread reply instead. See [IsmChatThreadSendTarget].
  final Rx<IsmChatThreadSendTarget?> _threadSendTarget =
      Rx<IsmChatThreadSendTarget?>(null);
  IsmChatThreadSendTarget? get threadSendTarget => _threadSendTarget.value;
  set threadSendTarget(IsmChatThreadSendTarget? value) =>
      _threadSendTarget.value = value;

  /// Bumped when the open chat inserts a message or saves its message map.
  ///
  /// Message loading records this before reading the local DB and ignores that
  /// snapshot if the counter moved, so a burst of group MQTT events cannot
  /// replace the list with an older copy.
  int _messagesGeneration = 0;
  int get messagesGeneration => _messagesGeneration;
  void bumpMessagesGeneration() => _messagesGeneration++;

  /// Bumped each time a database read replaces [messages].
  ///
  /// An incoming message shown in memory needs no reload from the database,
  /// unless a read replaced the list between showing it and saving it: that
  /// read could have missed it.
  int _messagesReplacedFromDb = 0;

  /// The chat's unread count when it opened, before it is marked read.
  int unreadAtOpen = 0;

  /// The chat's last message when it opened: the divider is placed once the
  /// list holds it (an earlier read can still miss the new messages).
  String _unreadThroughMessageId = '';

  /// The message the user had marked as unread, if any: the divider goes
  /// above it.
  String _unreadFromMessageId = '';

  /// The row the unread divider sits above, fixed once placed.
  String? _unreadDividerKey;
  bool _unreadDividerPlaced = false;

  /// True from opening until the open sync ([getMessagesFromAPI]) is done.
  /// Until then the local history can have a hole below the chat's last
  /// message (it came live after a dropped connection), so counting unread
  /// rows back from it would put the divider on messages already read.
  bool _unreadDividerAwaitsSync = false;

  /// [IsmChatMessageModel.listWidgetKey] of the first message that was
  /// unread when the chat opened; null when there is no divider.
  String? get unreadDividerKey => _unreadDividerKey;
  int get messagesReplacedFromDb => _messagesReplacedFromDb;

  /// Coalesces scheduleMessagesReload so a burst schedules one DB reload.
  Timer? _messagesReloadTimer;
  String? _pendingMessagesReloadId;

  final _predictionList = <IsmChatPrediction>[].obs;
  List<IsmChatPrediction> get predictionList => _predictionList;
  set predictionList(List<IsmChatPrediction> value) =>
      _predictionList.value = value;

  final RxBool _isLocaionSearch = false.obs;
  bool get isLocaionSearch => _isLocaionSearch.value;
  set isLocaionSearch(bool value) => _isLocaionSearch.value = value;

  final RxBool _showSendButton = false.obs;
  bool get showSendButton => _showSendButton.value;
  set showSendButton(bool value) => _showSendButton.value = value;

  final RxBool _isreplying = false.obs;
  bool get isreplying => _isreplying.value;
  set isreplying(bool value) => _isreplying.value = value;

  final RxBool _isUpdateController = true.obs;
  bool get isUpdateController => _isUpdateController.value;
  set isUpdateController(bool value) => _isUpdateController.value = value;

  final RxBool _isMemberSearch = false.obs;
  bool get isMemberSearch => _isMemberSearch.value;
  set isMemberSearch(bool value) => _isMemberSearch.value = value;

  final Rx<IsmChatMessageModel?> _replayMessage =
      Rx<IsmChatMessageModel?>(null);
  IsmChatMessageModel? get replayMessage => _replayMessage.value;
  set replayMessage(IsmChatMessageModel? value) => _replayMessage.value = value;

  final RxBool _isEditing = false.obs;
  bool get isEditing => _isEditing.value;
  set isEditing(bool value) => _isEditing.value = value;

  final Rx<IsmChatMessageModel?> _editingMessage =
      Rx<IsmChatMessageModel?>(null);
  IsmChatMessageModel? get editingMessage => _editingMessage.value;
  set editingMessage(IsmChatMessageModel? value) =>
      _editingMessage.value = value;

  final RxBool _isSearchSelect = false.obs;
  bool get isSearchSelect => _isSearchSelect.value;
  set isSearchSelect(bool value) => _isSearchSelect.value = value;

  final RxList<UserDetails> _groupMembers = <UserDetails>[].obs;
  List<UserDetails> get groupMembers => _groupMembers;
  set groupMembers(List<UserDetails> value) => _groupMembers.value = value;

  /// [groupMembers] as it changes, for [IsmChatGroupMembersView].
  Stream<List<UserDetails>> get groupMembersStream => _groupMembers.stream;

  /// A member whose role this user changed (`isAdmin`), or whom they removed
  /// (null). [groupMembers] can hold only part of a big group, so the full list
  /// cannot rely on it alone.
  final groupMemberChanges =
      StreamController<({String memberId, bool? isAdmin})>.broadcast();

  /// Counts the group type changes made on this device, so a details reply
  /// requested before one does not bring the old type back.
  int groupTypeRevision = 0;

  final RxList<UserDetails> _readMessageMembers = <UserDetails>[].obs;
  List<UserDetails> get readMessageMembers => _readMessageMembers;
  set readMessageMembers(List<UserDetails> value) =>
      _readMessageMembers.value = value;

  final RxList<UserDetails> _deliverdMessageMembers = <UserDetails>[].obs;
  List<UserDetails> get deliverdMessageMembers => _deliverdMessageMembers;
  set deliverdMessageMembers(List<UserDetails> value) =>
      _deliverdMessageMembers.value = value;

  /// `@` picker rows for the media caption field (empty → hidden). Kept
  /// apart from [mentionSuggestions] so the composer overlay stays closed.
  final RxList<UserDetails> captionMentionSuggestions = <UserDetails>[].obs;

  final RxList<UserDetails> _mentionSuggestions = <UserDetails>[].obs;
  List<UserDetails> get mentionSuggestions => _mentionSuggestions;
  set mentionSuggestions(List<UserDetails> value) =>
      _mentionSuggestions.value = value;

  final RxList<SelectedContact> _contactList = <SelectedContact>[].obs;
  List<SelectedContact> get contactList => _contactList;
  set contactList(List<SelectedContact> value) => _contactList.value = value;

  final RxList<SelectedContact> _contactSelectedList = <SelectedContact>[].obs;
  List<SelectedContact> get contactSelectedList => _contactSelectedList;
  set contactSelectedList(List<SelectedContact> value) =>
      _contactSelectedList.value = value;

  final RxList<SelectedContact> _searchContactList = <SelectedContact>[].obs;
  List<SelectedContact> get searchContactList => _searchContactList;
  set searchContactList(List<SelectedContact> value) =>
      _searchContactList.value = value;

  /// Prevents re-entrant contact fetches.
  ///
  /// If the user taps the "Contact" attachment multiple times while the SDK is
  /// still loading device contacts, subsequent taps can appear "unresponsive"
  /// because the permission + contact-query flow is already running.
  final RxBool _isFetchingContacts = false.obs;
  bool get isFetchingContacts => _isFetchingContacts.value;
  set isFetchingContacts(bool value) => _isFetchingContacts.value = value;

  /// The live camera. Only valid while [areCamerasInitialized] is true;
  /// prefer [activeCameraController], which is null when no camera is open.
  CameraController get cameraController => _cameraController!;

  /// The camera opened by [IsmChatCameraView], or null when it is closed.
  CameraController? get activeCameraController => _cameraController;

  final RxBool _areCamerasInitialized = false.obs;
  bool get areCamerasInitialized => _areCamerasInitialized.value;
  set areCamerasInitialized(bool value) => _areCamerasInitialized.value = value;

  /// The camera opens on the front lens first, then on the last lens used.
  final RxBool _isFrontCameraSelected = true.obs;
  bool get isFrontCameraSelected => _isFrontCameraSelected.value;
  set isFrontCameraSelected(bool value) => _isFrontCameraSelected.value = value;

  final RxBool _isRecording = false.obs;
  bool get isRecording => _isRecording.value;
  set isRecording(bool value) => _isRecording.value = value;

  final Rx<FlashMode> _flashMode = Rx<FlashMode>(FlashMode.auto);
  FlashMode get flashMode => _flashMode.value;
  set flashMode(FlashMode value) => _flashMode.value = value;

  final RxString _backgroundImage = ''.obs;
  String get backgroundImage => _backgroundImage.value;
  set backgroundImage(String value) => _backgroundImage.value = value;

  final RxString _backgroundColor = ''.obs;
  String get backgroundColor => _backgroundColor.value;
  set backgroundColor(String value) => _backgroundColor.value = value;

  final RxInt _assetsIndex = 0.obs;
  int get assetsIndex => _assetsIndex.value;
  set assetsIndex(int value) => _assetsIndex.value = value;

  final RxBool _isEnableRecordingAudio = false.obs;
  bool get isEnableRecordingAudio => _isEnableRecordingAudio.value;
  set isEnableRecordingAudio(bool value) =>
      _isEnableRecordingAudio.value = value;

  final RxInt _seconds = 0.obs;
  int get seconds => _seconds.value;
  set seconds(int value) => _seconds.value = value;

  final Rx<Duration> _myDuration = const Duration().obs;
  Duration get myDuration => _myDuration.value;
  set myDuration(Duration value) => _myDuration.value = value;

  final RxBool _isTyping = true.obs;
  bool get isTyping => _isTyping.value;
  set isTyping(bool value) => _isTyping.value = value;

  /// When this device last sent a typing notification, and for which chat
  /// (throttle state for `notifyTyping`).
  DateTime? _typingNotifiedAt;
  String _typingNotifiedConversationId = '';

  final RxBool _showDownSideButton = false.obs;
  bool get showDownSideButton => _showDownSideButton.value;
  set showDownSideButton(bool value) => _showDownSideButton.value = value;

  final RxBool _showMentionUserList = false.obs;
  bool get showMentionUserList => _showMentionUserList.value;
  set showMentionUserList(bool value) => _showMentionUserList.value = value;

  /// Keep track of all the auto scroll indices by their respective message's id to allow animating to them.
  final _autoScrollIndexById = <String, int>{}.obs;
  Map<String, int> get indexedMessageList => _autoScrollIndexById;
  set indexedMessageList(Map<String, int> value) =>
      _autoScrollIndexById.value = value;

  final RxBool _isMessageSeleted = false.obs;
  bool get isMessageSeleted => _isMessageSeleted.value;
  set isMessageSeleted(bool value) => _isMessageSeleted.value = value;

  /// Action offered by the selection bar while [isMessageSeleted].
  final Rx<IsmChatMessageSelectionAction> _messageSelectionAction =
      IsmChatMessageSelectionAction.delete.obs;
  IsmChatMessageSelectionAction get messageSelectionAction =>
      _messageSelectionAction.value;
  set messageSelectionAction(IsmChatMessageSelectionAction value) =>
      _messageSelectionAction.value = value;

  final _selectedMessage = <IsmChatMessageModel>[].obs;
  List<IsmChatMessageModel> get selectedMessage => _selectedMessage;
  set selectedMessage(List<IsmChatMessageModel> value) =>
      _selectedMessage.value = value;

  /// Attachment tiles in display order (WhatsApp order). Visible tiles are
  /// filtered by [IsmChatPageProperties.attachments]. `late` so labels resolve
  /// through l10n after SDK init. Icon colors come from
  /// [IsmChatAttachmentCardTheme.iconColors]; [backgroundColor] is the fallback.
  late List<IsmChatBottomSheetAttachmentModel> attachments = [
    IsmChatBottomSheetAttachmentModel(
      label: IsmChatStrings.photos,
      backgroundColor: IsmChatColors.attachmentPhotos,
      icon: Icons.photo_library_rounded,
      attachmentType: IsmChatAttachmentType.gallery,
    ),
    IsmChatBottomSheetAttachmentModel(
      label: IsmChatStrings.camera,
      backgroundColor: IsmChatColors.attachmentCamera,
      icon: Icons.camera_alt_rounded,
      attachmentType: IsmChatAttachmentType.camera,
    ),
    IsmChatBottomSheetAttachmentModel(
      label: IsmChatStrings.location,
      backgroundColor: IsmChatColors.attachmentLocation,
      icon: Icons.location_on_rounded,
      attachmentType: IsmChatAttachmentType.location,
    ),
    IsmChatBottomSheetAttachmentModel(
      label: IsmChatStrings.contactLabel,
      backgroundColor: IsmChatColors.attachmentContact,
      icon: Icons.account_circle_rounded,
      attachmentType: IsmChatAttachmentType.contact,
    ),
    IsmChatBottomSheetAttachmentModel(
      label: IsmChatStrings.document,
      backgroundColor: IsmChatColors.attachmentDocument,
      icon: Icons.insert_drive_file_rounded,
      attachmentType: IsmChatAttachmentType.document,
    ),
  ];

  final RxBool _canCallCurrentApi = false.obs;
  bool get canCallCurrentApi => _canCallCurrentApi.value;
  set canCallCurrentApi(bool value) => _canCallCurrentApi.value = value;

  /// One-shot rebind when the same chat route switches conversation
  /// (e.g. profile → Message another user) without pushing a new chat page.
  ///
  /// Consumed by [IsmChatPageView] on stack-return so it does not restore the
  /// previous conversation id over the intentional switch.
  String? _rebindConversationId;

  /// Set with [setRebindConversationId] when profile → Message switches chats.
  bool _profileMessageRebindPending = false;

  void setRebindConversationId(String conversationId) {
    _rebindConversationId = conversationId;
  }

  void markProfileMessageRebindPending() {
    _profileMessageRebindPending = true;
  }

  bool consumeProfileMessageRebindPending() {
    final pending = _profileMessageRebindPending;
    _profileMessageRebindPending = false;
    return pending;
  }

  String? consumeRebindConversationId() {
    final id = _rebindConversationId;
    _rebindConversationId = null;
    return id;
  }

  /// Incremented on every chat open so overlapping [startInit] runs from an
  /// older navigation can bail out instead of clearing/loading wrong data.
  int chatOpenGeneration = 0;

  final _groupEligibleUser = <SelectedMembers>[].obs;
  List<SelectedMembers> get groupEligibleUser => _groupEligibleUser;
  set groupEligibleUser(List<SelectedMembers> value) =>
      _groupEligibleUser.value = value;

  final _userReactionList = <UserDetails>[].obs;
  List<UserDetails> get userReactionList => _userReactionList;
  set userReactionList(List<UserDetails> value) =>
      _userReactionList.value = value;

  final RxBool _isVideoVisible = true.obs;
  bool get isVideoVisible => _isVideoVisible.value;
  set isVideoVisible(bool value) => _isVideoVisible.value = value;

  final RxBool _isCameraView = false.obs;
  bool get isCameraView => _isCameraView.value;
  set isCameraView(bool value) => _isCameraView.value = value;

  final RxBool _isActionAllowed = false.obs;
  bool get isActionAllowed => _isActionAllowed.value;
  set isActionAllowed(bool value) => _isActionAllowed.value = value;

  final RxBool _isCoverationApiDetails = true.obs;
  bool get isCoverationApiDetails => _isCoverationApiDetails.value;
  set isCoverationApiDetails(bool value) =>
      _isCoverationApiDetails.value = value;

  final RxList<WebMediaModel> _webMedia = <WebMediaModel>[].obs;
  RxList<WebMediaModel> get webMedia => _webMedia;
  set webMedia(List<WebMediaModel> value) => _webMedia.value = value;

  final RxBool _isProcessingMedia = false.obs;
  bool get isProcessingMedia => _isProcessingMedia.value;
  set isProcessingMedia(bool value) => _isProcessingMedia.value = value;

  final RxInt _mediaAssetsTotal = 0.obs;
  int get mediaAssetsTotal => _mediaAssetsTotal.value;
  set mediaAssetsTotal(int value) => _mediaAssetsTotal.value = value;

  /// Bumped when gallery selection is cancelled or a new pick starts so an
  /// in-flight asset preparation loop stops writing to [webMedia].
  int mediaProcessingGeneration = 0;

  int _lastMediaSentAt = 0;

  /// Monotonic sentAt for outbound media — avoids DB key collisions when
  /// multiple attachments are sent in the same millisecond.
  int nextUniqueMediaSentAt() {
    var now = DateTime.now().millisecondsSinceEpoch;
    if (now <= _lastMediaSentAt) {
      now = _lastMediaSentAt + 1;
    }
    _lastMediaSentAt = now;
    return now;
  }

  /// While > 0, [sendMessage] skips per-message DB reloads during batch media upload.
  int activeBatchMediaUploads = 0;

  final Rx<OverlayEntry?> _attchmentOverlayEntry = Rx<OverlayEntry?>(null);
  OverlayEntry? get attchmentOverlayEntry => _attchmentOverlayEntry.value;
  set attchmentOverlayEntry(OverlayEntry? value) =>
      _attchmentOverlayEntry.value = value;

  final Rx<OverlayEntry?> _messageHoldOverlayEntry = Rx<OverlayEntry?>(null);
  OverlayEntry? get messageHoldOverlayEntry => _messageHoldOverlayEntry.value;
  set messageHoldOverlayEntry(OverlayEntry? value) =>
      _messageHoldOverlayEntry.value = value;

  final RxInt _onMessageHoverIndex = 0.obs;
  int get onMessageHoverIndex => _onMessageHoverIndex.value;
  set onMessageHoverIndex(int value) => _onMessageHoverIndex.value = value;

  final Rx<AnimationController?> _fabAnimationController =
      Rx<AnimationController?>(null);
  AnimationController? get fabAnimationController =>
      _fabAnimationController.value;
  set fabAnimationController(AnimationController? value) =>
      _fabAnimationController.value = value;

  final RxBool _isLoadingContact = false.obs;
  bool get isLoadingContact => _isLoadingContact.value;
  set isLoadingContact(bool value) => _isLoadingContact.value = value;

  final RxString _audioPaht = ''.obs;
  String get audioPaht => _audioPaht.value;
  set audioPaht(String value) => _audioPaht.value = value;

  final _searchMessages = <IsmChatMessageModel>[].obs;
  List<IsmChatMessageModel> get searchMessages => _searchMessages;
  set searchMessages(List<IsmChatMessageModel> value) =>
      _searchMessages.value = value;

  /// Inline loader for message search (avoids modal [IsmChatUtility.showLoader]).
  final RxBool _isSearchMessagesLoading = false.obs;
  bool get isSearchMessagesLoading => _isSearchMessagesLoading.value;
  set isSearchMessagesLoading(bool value) =>
      _isSearchMessagesLoading.value = value;

  final RxBool _isBroadcast = false.obs;
  bool get isBroadcast => _isBroadcast.value;
  set isBroadcast(bool value) => _isBroadcast.value = value;

  final RxInt _mediaDownloadProgress = 0.obs;
  int get mediaDownloadProgress => _mediaDownloadProgress.value;
  set mediaDownloadProgress(int value) {
    _mediaDownloadProgress.value = value;
  }

  late AudioRecorder recordVoice;

  /// Whether [recordVoice] was created (it is `late`). One recorder per
  /// controller: a new native recorder used to be created on every chat open.
  bool _hasRecorder = false;

  /// Composer input / focus listeners are attached once per controller;
  /// every chat open used to add another copy of each.
  bool _inputListenersAdded = false;

  /// Cached [availableCameras] result: querying the camera list on every
  /// open added noticeable delay.
  var _cameras = <CameraDescription>[];

  /// One controller at a time: holding a second one open is what made
  /// Android fail with "camera in use" on the next open.
  CameraController? _cameraController;

  /// Bumped on every camera start/stop. An `initialize()` that finishes
  /// after a newer start/stop is stale and disposes its own controller.
  int _cameraGeneration = 0;

  /// True from the camera tap until the camera screen closes. Taps in that
  /// window are ignored, so repeated taps cannot stack camera screens.
  bool _isCameraOpen = false;

  /// The [IsmChatCameraView] state that owns the camera, if any.
  Object? _cameraOwner;

  /// True while the lens switch button is restarting the camera.
  bool _isSwitchingCamera = false;

  /// True while a photo is being captured.
  bool _isCapturingPhoto = false;

  /// True while a camera permission dialog is on screen.
  bool _isCameraDialogOpen = false;

  /// Microphone was refused for the camera: video records without sound.
  /// The dialog explaining it is shown once per controller.
  bool _cameraAudioDenied = false;

  LayerLink messageHoldLink = LayerLink();

  Timer? conversationDetailsApTimer;

  Timer? forRecordTimer;

  List<SelectedMembers> groupEligibleUserDuplicate = [];

  List<MentionModel> userMentionedList = [];

  List<Emoji> reactions = [];

  bool didReactedLast = false;

  final ismChatDebounce = IsmChatDebounce();

  AnimationController? holdController;

  Animation<double>? holdAnimation;

  UserDetails? currentUser;

  bool get hasOverlay =>
      messageHoldOverlayEntry != null || attchmentOverlayEntry != null;
}
