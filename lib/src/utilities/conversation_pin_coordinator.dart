import 'dart:async';
import 'dart:math';

import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// Single source of truth for pinned conversations.
///
/// A pin belongs to the signed-in user only. The chat list is rebuilt from the
/// local database, so the server's pinned-first order is applied again here.
///
/// [IsmChatFeature.pinConversation] gates what users see (swipe action, icon
/// and order). Pin state is stored and status rows are hidden either way,
/// because the same user can pin from another client.
///
/// See also: `docs/PIN_CONVERSATION.md`.
class IsmChatConversationPinCoordinator {
  const IsmChatConversationPinCoordinator._(); // coverage:ignore-line

  /// Whether the host added [IsmChatFeature.pinConversation] to
  /// `IsmChatPageProperties.features`.
  static bool get isEnabled => IsmChatProperties.chatPageProperties.features
      .contains(IsmChatFeature.pinConversation);

  static int _revision = 0;

  /// Goes up with every pin change made or received on this device.
  ///
  /// A list response requested under an older revision may predate that
  /// change, so its pin state must be ignored.
  static int get revision => _revision;

  /// Whether [conversation] should be shown as pinned.
  static bool isPinned(IsmChatConversationModel conversation) =>
      isEnabled && conversation.isPinned == true;

  /// Whether [message] only records a pin, an unpin or a changed
  /// conversation setting.
  ///
  /// The server keeps these as status messages. They have no body, so they
  /// would show up in the chat as empty bubbles.
  static bool isStatusMessage(IsmChatMessageModel message) =>
      isStatusAction(message.action) ||
      message.action == IsmChatActionEvents.conversationSettingsUpdated.name;

  /// Whether a wire/list [action] is a pin or unpin status event.
  ///
  /// Reuse for [IsmChatMessageModel.action] and
  /// [LastMessageDetails.action] — same strings from MQTT and the
  /// conversation-list API.
  static bool isStatusAction(String? action) =>
      action == IsmChatActionEvents.conversationPinned.name ||
      action == IsmChatActionEvents.conversationUnpinned.name;

  /// Chat-list subtitle when [lastMessageDetails.action] is pin/unpin.
  ///
  /// Status rows have an empty [LastMessageDetails.body]; the list must
  /// still show a clear line. Returns `null` for every other action so
  /// callers can fall through to normal [LastMessageDetails.messageBody].
  static String? listPreviewText(String? action) {
    if (action == IsmChatActionEvents.conversationPinned.name) {
      return IsmChatStrings.youPinnedConversation;
    }
    if (action == IsmChatActionEvents.conversationUnpinned.name) {
      return IsmChatStrings.youUnpinnedConversation;
    }
    return null;
  }

  /// Moves pinned conversations to the front, newest pin first. Unpinned ones
  /// keep their order. Returns [conversations] as is when the feature is off.
  static List<IsmChatConversationModel> pinnedFirst(
    List<IsmChatConversationModel> conversations,
  ) {
    if (!isEnabled) return conversations;
    final pinned = conversations.where((c) => c.isPinned == true).toList();
    if (pinned.isEmpty) return conversations;
    pinned.sort((a, b) {
      final byTime = (b.pinnedAt ?? 0).compareTo(a.pinnedAt ?? 0);
      // List.sort is not stable: without this, equal times could swap rows.
      return byTime != 0
          ? byTime
          : (a.conversationId ?? '').compareTo(b.conversationId ?? '');
    });
    return [...pinned, ...conversations.where((c) => c.isPinned != true)];
  }

  /// Saves a pin change the server has accepted and updates the chat list.
  ///
  /// Pass [pinnedAt] when the server sent the time. Otherwise the pin is
  /// placed above every other one, even if this device's clock is behind.
  static Future<void> applyChange({
    required String conversationId,
    required bool isPinned,
    int? pinnedAt,
  }) async {
    if (conversationId.isEmpty) return;
    // Before the first await, so responses already in flight count as old.
    _revision++;

    final hasList = IsmChatUtility.conversationControllerRegistered;
    final time = !isPinned
        ? null
        : pinnedAt ??
            _nextPinnedAt(
              hasList
                  ? IsmChatUtility.conversationController.conversations
                  : const [],
            );

    await _savePinState(conversationId, isPinned: isPinned, pinnedAt: time);

    // Logout can remove the controller while the row is being saved.
    if (!IsmChatUtility.conversationControllerRegistered) return;
    final controller = IsmChatUtility.conversationController;
    // Patch the loaded rows: a reload decodes the whole database, and would
    // also drop an active search.
    if (controller.conversations
        .any((c) => c.conversationId == conversationId)) {
      controller.conversations = controller.orderConversations([
        for (final conversation in controller.conversations)
          conversation.conversationId == conversationId
              ? conversation.copyWith(isPinned: isPinned, pinnedAt: time)
              : conversation,
      ]);
    }
    refreshFromServer();
  }

  /// Syncs the first page: exact pin times, plus a pinned conversation that
  /// was never loaded on this device. Skipped during a search, which a list
  /// sync would replace with the full list.
  static void refreshFromServer() {
    if (!IsmChatUtility.conversationControllerRegistered) return;
    final controller = IsmChatUtility.conversationController;
    if (controller.isSearchingConversations) return;
    unawaited(controller.getChatConversations());
  }

  /// Unpins stored conversations that [firstPage] proves are not pinned now.
  ///
  /// Needed when a chat was unpinned elsewhere while this device was offline:
  /// its row can be on a later page, so the normal sync would not reach it.
  /// [limit] is the page size that was requested.
  static Future<void> clearStalePins(
    List<IsmChatConversationModel> firstPage, {
    required int limit,
  }) async {
    if (!IsmChatUtility.conversationControllerRegistered) return;
    // Older backends do not send pin state.
    if (firstPage.every((c) => c.isPinned == null)) return;

    // Pinned rows come first, so a short page or one that reaches the
    // unpinned rows holds every pin. A page full of pins only covers pins
    // newer than its oldest one.
    final hasEveryPin =
        firstPage.length < limit || firstPage.any((c) => c.isPinned != true);
    final oldestPinOnPage = hasEveryPin
        ? null
        : firstPage.map((c) => c.pinnedAt ?? 0).reduce(min);

    final idsOnPage = firstPage.map((c) => c.conversationId).toSet();
    final stale = IsmChatUtility.conversationController.conversations
        .where(
          (c) =>
              c.isPinned == true &&
              !idsOnPage.contains(c.conversationId) &&
              (oldestPinOnPage == null || (c.pinnedAt ?? 0) > oldestPinOnPage),
        )
        .map((c) => c.conversationId ?? '')
        .toList();

    final startRevision = _revision;
    for (final conversationId in stale) {
      // The user pinned or unpinned meanwhile; the sync that follows that
      // change will finish this with newer data.
      if (startRevision != _revision) return;
      await _savePinState(conversationId, isPinned: false);
    }
  }

  static Future<void> _savePinState(
    String conversationId, {
    required bool isPinned,
    int? pinnedAt,
  }) async {
    await IsmChatConfig.dbWrapper?.updateConversation(
      conversationId: conversationId,
      update: (stored) =>
          stored?.copyWith(isPinned: isPinned, pinnedAt: pinnedAt),
    );
  }

  static int _nextPinnedAt(List<IsmChatConversationModel> conversations) =>
      conversations.fold(
        DateTime.now().millisecondsSinceEpoch,
        (latest, c) =>
            c.isPinned == true ? max(latest, (c.pinnedAt ?? 0) + 1) : latest,
      );
}
