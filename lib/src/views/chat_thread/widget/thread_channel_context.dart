import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// Slack-style **replied to a thread:** label, with the parent subject on the
/// next line, just above the channel bubble for an also-sent thread reply. The
/// subject takes one line, never wider than the widest [MessageBubble]. Spacing
/// to [MessageBubble] is owned by
/// [MessageCard._threadAwareMessageBody] (gap above the line + below before the bubble).
///
/// Only shown when [IsmChatThreadCoordinator.shouldShowChannelThreadContext] is
/// true. Tapping opens the same thread panel as **View thread** in the focus
/// menu. Hosts can replace the row via
/// [IsmChatThreadProperties.channelThreadContextBuilder].
class IsmChatThreadChannelContext extends StatelessWidget {
  const IsmChatThreadChannelContext({
    required this.message,
    super.key,
  });

  final IsmChatMessageModel message;

  @override
  Widget build(BuildContext context) {
    if (!IsmChatThreadCoordinator.shouldShowChannelThreadContext(message)) {
      return const SizedBox.shrink();
    }

    final custom = IsmChatProperties.threadProperties.channelThreadContextBuilder
        ?.call(context, message);
    if (custom != null) return custom;

    return GetBuilder<IsmChatPageController>(
      tag: IsmChat.i.chatPageTag,
      builder: (controller) {
        final parent = IsmChatThreadCoordinator.resolveParentInTimeline(
          message,
          controller.messages,
        );
        final subject =
            IsmChatThreadCoordinator.threadReplyContextSubject(parent);
        return IsmChatTapHandler(
          onTap: () {
            final root = IsmChatThreadCoordinator.resolveThreadPanelRoot(
              message,
              controller.messages,
            );
            // Tapping "replied to a thread" is to read it: no keyboard.
            IsmChat.i.openThread(
              root,
              conversation: controller.conversation,
              autofocusComposer: false,
            );
          },
          // Two lines: the label, then the parent subject under it.
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth:
                  MessageBubble.shellConstraints(context, message).maxWidth,
            ),
            child: Column(
              key: const Key('ism-thread-channel-context'),
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: message.sentByMe
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.start,
              children: [
                Text(
                  IsmChatStrings.repliedToThreadPrefix.trimRight(),
                  key: const Key('ism-thread-channel-context-label'),
                  style: message.channelThreadContextStyle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  subject,
                  key: const Key('ism-thread-channel-context-subject'),
                  style: message.channelThreadContextSubjectStyle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}