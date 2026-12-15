part of '../chat_page_controller.dart';
// coverage:ignore-file
// Gesture / tap handlers that push routes and sheets.

mixin IsmChatTapsController on GetxController {
  /// Gets the controller instance.
  /// 
  /// This getter attempts to use the current instance (this) first,
  /// and falls back to GetX lookup if needed. This prevents errors
  /// when the controller is accessed before it's fully registered in GetX.
  IsmChatPageController get _controller {
    // If this is already an IsmChatPageController, use it directly
    // This prevents the "controller not found" error during initialization
    if (this is IsmChatPageController) {
      return this as IsmChatPageController;
    }
    // Fallback to GetX lookup for cases where mixin might be used elsewhere
    return IsmChatUtility.chatPageController;
  }

  void onMessageTap({
    required BuildContext context,
    required IsmChatMessageModel message,
  }) async {
    _controller.closeOverlay();
    final response =
        await IsmChatProperties.chatPageProperties.onMessageTap?.call(
      context,
      message,
      _controller.conversation,
    );
    if (response?.shouldGoToMediaPreview ?? true) {
      if (message.messageType != IsmChatMessageType.reply) {
        if ([
          IsmChatCustomMessageType.image,
          IsmChatCustomMessageType.video,
          IsmChatCustomMessageType.file,
          IsmChatCustomMessageType.multipleAttachments,
          if (!IsmChatResponsive.isWeb(
              IsmChatConfig.kNavigatorKey.currentContext ??
                  IsmChatConfig.context))
            IsmChatCustomMessageType.contact,
        ].contains(
          message.customType,
        )) {
          _controller.tapForMediaPreview(message);
        } else if (message.customType == IsmChatCustomMessageType.location) {
          // Never launch the raw body / URL of a received message: it may
          // point at a phishing page or another app's deep link.
          final uri = IsmChatUtility.locationMessageUri(message);
          if (uri == null) {
            IsmChatLog.error('Location message has no safe map link');
          } else {
            try {
              await launchUrl(uri, mode: LaunchMode.externalApplication);
            } catch (e, st) {
              IsmChatLog.error('Opening location failed: $e', st);
            }
          }
        }
      }
    }
    if (response?.shouldUpdateMessage ?? true) {
      if (message.sentByMe == false) {
        unawaited(
          _controller.updateMessage(
            messageId: message.messageId ?? '',
            conversationId: message.conversationId ?? '',
            isOpponentMessage: true,
            metaData: response?.metaData != null
                ? IsmChatMetaData.fromMap(
                    response?.metaData ?? {},
                  )
                : null,
          ),
        );
      }
    }
  }
}
