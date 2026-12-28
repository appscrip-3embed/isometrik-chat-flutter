import 'dart:async';
import 'dart:math';

import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// Single source of truth for "Mark as unread" on a message
/// ([IsmChatFeature.markMessageUnread]).
///
/// The user stays in the chat after marking, and an open chat reports itself
/// read in many places. So reads for that chat are paused until it is opened
/// again or the user sends a message. The marked message is kept on the stored
/// conversation ([IsmChatConversationModel.markedUnreadMessageId]) for the
/// "N unread messages" divider.
///
/// See also: `docs/MARK_UNREAD.md`.
class IsmChatMarkUnreadCoordinator {
  const IsmChatMarkUnreadCoordinator._(); // coverage:ignore-line

  /// Whether the host added [IsmChatFeature.markMessageUnread] to
  /// `IsmChatPageProperties.features`.
  static bool get isEnabled => IsmChatProperties.chatPageProperties.features
      .contains(IsmChatFeature.markMessageUnread);

  static final Set<String> _paused = {};
  static final Set<String> _requests = {};
  static final Map<String, Set<Future<void>>> _readsInFlight = {};

  /// Whether [conversationId] must not be marked read now.
  static bool isReadPaused(String? conversationId) =>
      _paused.contains(conversationId?.trim() ?? '');

  /// Opening a chat, or sending in it, reads it again.
  static void resumeReads(String? conversationId) =>
      _paused.remove(conversationId?.trim() ?? '');

  /// Forgets every paused chat (logout).
  static void reset() => _paused.clear();

  /// Runs the read request [send], unless reads for [conversationId] are
  /// paused. Every read call goes through here, so [markUnread] can wait for
  /// the ones already on their way.
  static Future<void> read(
    String conversationId,
    Future<void> Function() send,
  ) async {
    final id = conversationId.trim();
    if (isReadPaused(id)) return;
    final request = send();
    final running = _readsInFlight.putIfAbsent(id, () => {})..add(request);
    try {
      await request;
    } finally {
      running.remove(request);
      if (running.isEmpty) _readsInFlight.remove(id);
    }
  }

  /// [next] as it should be saved for a chat that is being read: nothing
  /// unread, unless a message in it was marked unread. [current] is the row
  /// before the change.
  static IsmChatConversationModel afterRead(
    IsmChatConversationModel current,
    IsmChatConversationModel next,
  ) =>
      isReadPaused(current.conversationId)
          ? next.copyWith(
              unreadMessagesCount: current.unreadMessagesCount ?? 0,
              markedUnreadMessageId: current.markedUnreadMessageId,
            )
          : next.copyWith(unreadMessagesCount: 0, markedUnreadMessageId: '');

  /// Messages from [fromId] up to [throughId] (default: the newest), own ones
  /// included. 0 when the marked message is not in [messages].
  static int countFrom(
    List<IsmChatMessageModel> messages,
    String fromId, {
    String throughId = '',
  }) {
    final from = messages.indexWhere((m) => m.messageId == fromId);
    if (from < 0) return 0;
    final through = throughId.isEmpty
        ? -1
        : messages.indexWhere((m) => m.messageId == throughId);
    final end = through < from ? messages.length : through + 1;
    return max(
      1,
      messages.sublist(from, end).where((m) => m.isEligibleForMarkUnread).length,
    );
  }

  /// Marks a message unread for the signed-in user only. Returns whether the
  /// server accepted; nothing changes when it did not.
  static Future<bool> markUnread({
    required String conversationId,
    required String messageId,
  }) async {
    if (!isEnabled) {
      IsmChatLog.error(
        'markMessageUnread ignored: add IsmChatFeature.markMessageUnread to '
        'IsmChatPageProperties.features',
      );
      return false;
    }
    final id = conversationId.trim();
    final message = messageId.trim();
    if (id.isEmpty || message.isEmpty || !_requests.add(id)) return false;

    final wasPaused = !_paused.add(id);
    try {
      // A read that reaches the server after this call would undo it.
      await Future.wait([...?_readsInFlight[id]]);
      final accepted = await IsmChatUtility.conversationController.viewModel
          .markMessageUnread(conversationId: id, messageId: message);
      if (!accepted) {
        IsmChatUtility.showToast(IsmChatStrings.markUnreadFailed);
        // Reads asked for meanwhile were dropped.
        if (!wasPaused && _paused.remove(id)) _readOpenChat(id);
        return false;
      }
      if (!isReadPaused(id)) {
        // Opened again while the request ran: the user is reading it.
        _readOpenChat(id);
        return true;
      }
      await _saveMark(id, message);
      return true;
    } finally {
      _requests.remove(id);
    }
  }

  /// The user sent a message in [conversationId]: the unread ones were seen.
  static void onOwnMessageSent(String conversationId) {
    if (!isReadPaused(conversationId)) return;
    resumeReads(conversationId);
    final page = _openPage(conversationId);
    if (page == null) return;
    unawaited(page.readAllMessages());
    unawaited(page.updateUnreadMessgaeCount());
  }

  static Future<void> _saveMark(String id, String messageId) async {
    if (!IsmChatUtility.conversationControllerRegistered) return;
    final count = countFrom(_openPage(id)?.messages ?? const [], messageId);
    IsmChatConversationModel mark(IsmChatConversationModel row) => row.copyWith(
          unreadMessagesCount:
              count > 0 ? count : max(1, row.unreadMessagesCount ?? 0),
          markedUnreadMessageId: messageId,
        );
    await IsmChatUtility.conversationController.updateConversationRow(
      conversationId: id,
      scope: IsmChatMessageScope.none,
      show: mark,
      // Opened again while this waited in the write queue: leave it read.
      save: (stored) =>
          stored == null || !isReadPaused(id) ? null : mark(stored),
    );
    if (Get.isRegistered<IsmChatMqttController>()) {
      unawaited(
        Get.find<IsmChatMqttController>().getChatConversationsUnreadCount(),
      );
    }
  }

  static void _readOpenChat(String id) {
    final page = _openPage(id);
    if (page != null) unawaited(page.readAllMessages());
  }

  static IsmChatPageController? _openPage(String id) {
    if (!IsmChatUtility.chatPageControllerRegistered) return null;
    final page = IsmChatUtility.chatPageController;
    return page.conversation?.conversationId == id ? page : null;
  }
}
