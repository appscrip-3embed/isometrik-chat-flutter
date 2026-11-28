import 'package:flutter/animation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

void main() {
  group('IsmChatPageView.shouldReloadOnBecomingCurrent', () {
    test('does not reload when a popup closed over the same chat', () {
      // Reaction / attachment sheets and dialogs also make the chat route
      // non-current; reloading there resets the reader's scroll position.
      expect(
        IsmChatPageView.shouldReloadOnBecomingCurrent(
          openedConversationId: 'chat-1',
          currentConversationId: 'chat-1',
          rebindConversationId: null,
        ),
        isFalse,
      );
    });

    test('reloads when a stacked chat page overwrote the shared controller',
        () {
      expect(
        IsmChatPageView.shouldReloadOnBecomingCurrent(
          openedConversationId: 'chat-1',
          currentConversationId: 'chat-2',
          rebindConversationId: null,
        ),
        isTrue,
      );
    });

    test('reloads when this route was rebound to another chat', () {
      expect(
        IsmChatPageView.shouldReloadOnBecomingCurrent(
          openedConversationId: 'chat-2',
          currentConversationId: 'chat-2',
          rebindConversationId: 'chat-2',
        ),
        isTrue,
      );
    });

    test('reloads when rebound to new 1:1 with empty conversation id', () {
      expect(
        IsmChatPageView.shouldReloadOnBecomingCurrent(
          openedConversationId: 'group-chat-1',
          currentConversationId: '',
          rebindConversationId: '',
        ),
        isTrue,
      );
    });

    test('reloads when rebind is empty and opened id not yet updated', () {
      expect(
        IsmChatPageView.shouldReloadOnBecomingCurrent(
          openedConversationId: '',
          currentConversationId: '',
          rebindConversationId: '',
        ),
        isTrue,
      );
    });

    test('does nothing before this route resolved its conversation', () {
      expect(
        IsmChatPageView.shouldReloadOnBecomingCurrent(
          openedConversationId: '',
          currentConversationId: 'chat-1',
          rebindConversationId: null,
        ),
        isFalse,
      );
    });
  });

  group('IsmChatPageView.isShownAsTopPage', () {
    test('is shown when a popup covers the chat', () {
      expect(
        IsmChatPageView.isShownAsTopPage(
          isCurrentRoute: false,
          secondaryAnimationStatus: AnimationStatus.dismissed,
        ),
        isTrue,
      );
    });

    test('is hidden when a full page is stacked on the chat', () {
      expect(
        IsmChatPageView.isShownAsTopPage(
          isCurrentRoute: false,
          secondaryAnimationStatus: AnimationStatus.completed,
        ),
        isFalse,
      );
    });

    test('is shown when this chat is the current route', () {
      expect(
        IsmChatPageView.isShownAsTopPage(
          isCurrentRoute: true,
          secondaryAnimationStatus: AnimationStatus.dismissed,
        ),
        isTrue,
      );
    });
  });

  group('IsmChatPageView.shouldAttachMessagesScrollController', () {
    test('stays attached under a non-chat page (media, message info)', () {
      // Re-attaching later would reset the reverse list to the latest message.
      expect(
        IsmChatPageView.shouldAttachMessagesScrollController(
          isShownAsTopPage: false,
          hasChatPageAbove: false,
        ),
        isTrue,
      );
    });

    test('hands the controller to a chat page stacked above', () {
      expect(
        IsmChatPageView.shouldAttachMessagesScrollController(
          isShownAsTopPage: false,
          hasChatPageAbove: true,
        ),
        isFalse,
      );
    });

    test('attaches when shown, even while the page above is popping', () {
      expect(
        IsmChatPageView.shouldAttachMessagesScrollController(
          isShownAsTopPage: true,
          hasChatPageAbove: true,
        ),
        isTrue,
      );
    });
  });
}
