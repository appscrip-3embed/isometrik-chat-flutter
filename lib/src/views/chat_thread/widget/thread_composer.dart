import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/utilities/blob_io.dart'
    if (dart.library.html) 'package:isometrik_chat_flutter/src/utilities/blob_html.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

/// Composer at the bottom of the thread panel.
///
/// Visual parity with [IsmChatMessageField]: chat text-field theme, mobile
/// emoji prefix, web emoji/attach chips, voice-note chrome, and mic/send.
/// The emoji / GIF panel lives in [IsmChatThreadView] below this widget
/// ([IsmChatComposerEmojiBoard]), matching the channel layout.
class IsmChatThreadComposer extends StatelessWidget {
  const IsmChatThreadComposer({required this.controller, super.key});

  final IsmChatThreadController controller;

  IsmChatThreadProperties get _props => IsmChatProperties.threadProperties;

  /// Composer colors/icons follow [IsmChatMessageField] via
  /// [IsmChatPageTheme.textFiledTheme] (same paths as the channel composer).
  IsmChatTextFiledTheme? get _textFiledTheme =>
      IsmChatConfig.chatTheme.chatPageTheme?.textFiledTheme;

  @override
  Widget build(BuildContext context) {
    final threadTheme = IsmChatThemeResolver.threadFromConfig(context);
    // Recording timer only — matches [IsmChatMessageField] (resolved defaults).
    final textFieldTheme = IsmChatThemeResolver.textFieldFromConfig(context);
    return Obx(
      () => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (controller.sendErrorMessage.isNotEmpty) ...[
            Text(controller.sendErrorMessage,
                style: threadTheme.errorTextStyle),
            IsmChatDimens.boxHeight4,
          ],
          if (controller.showMentionUserList &&
              controller.mentionSuggestions.isNotEmpty) ...[
            IsmChatMentionSuggestionList(
              key: const Key('ism-thread-mention-list'),
              suggestions: controller.mentionSuggestions.toList(),
              onSelect: controller.selectMention,
            ),
            IsmChatDimens.boxHeight4,
          ],
          Row(
            mainAxisSize: MainAxisSize.max,
            crossAxisAlignment: CrossAxisAlignment.center,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (controller.isEnableRecordingAudio) ...[
                Expanded(child: _recordingBar(context, textFieldTheme)),
              ] else ...[
                if (IsmChatResponsive.isWeb(context)) ...[
                  if (_props.isEmojiEnabled) ...[
                    Container(
                      margin: IsmChatDimens.edgeInsetsBottom4,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: IsmChatConfig.chatTheme.primaryColor,
                      ),
                      child: _ThreadEmojiButton(
                        controller: controller,
                        color: IsmChatColors.whiteColor,
                      ),
                    ),
                    IsmChatDimens.boxWidth8,
                  ],
                  if (_props.showAttachments &&
                      IsmChatProperties
                          .chatPageProperties.attachments.isNotEmpty) ...[
                    Container(
                      margin: IsmChatDimens.edgeInsetsBottom4,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: IsmChatConfig.chatTheme.primaryColor,
                      ),
                      child: _ThreadWebAttachButton(controller: controller),
                    ),
                    IsmChatDimens.boxWidth2,
                  ],
                ],
                Expanded(
                  child: Container(
                    margin: IsmChatDimens.edgeInsets4.copyWith(
                      bottom: controller.replyTo != null
                          ? IsmChatDimens.twelve
                          : IsmChatDimens.eight,
                    ),
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: _textFiledTheme?.borderColor ??
                            IsmChatConfig.chatTheme.primaryColor!,
                      ),
                      borderRadius: BorderRadius.circular(IsmChatDimens.twenty),
                      color: _textFiledTheme?.backgroundColor ??
                          IsmChatConfig.chatTheme.backgroundColor,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (controller.isEditing)
                          IsmChatComposerEditBar(
                            onDismiss: controller.cancelEditMessage,
                          ),
                        if (controller.replyTo != null)
                          IsmChatComposerReplyBar(
                            key: const Key('ism-thread-reply-to-chip'),
                            parentMessage: controller.replyTo!,
                            messageBody: IsmChatComposerReplyBar.displayBodyFor(
                              controller.replyTo,
                            ),
                            conversation: controller.conversation,
                            onDismiss: controller.clearReplyTo,
                          ),
                        Row(
                          children: [
                        Expanded(
                          child: TextField(
                            key: const Key('ism-thread-composer-field'),
                            controller: controller.replyController,
                            focusNode: controller.replyFocusNode,
                            minLines: 1,
                            maxLines: 4,
                            textCapitalization: TextCapitalization.sentences,
                            style: _textFiledTheme?.inputTextStyle,
                            cursorColor: _textFiledTheme?.cursorColor ??
                                IsmChatConfig.chatTheme.primaryColor,
                            onSubmitted: (_) => _sendText(),
                            onTap: controller.onReplyFieldTap,
                            onTapOutside: (_) => IsmChatUtility.hideKeyboard(),
                            onChanged: controller.handleComposerTextChanged,
                            decoration: InputDecoration(
                              hintText: _props.composerHintText ??
                                  IsmChatStrings.threadReplyHint,
                              hintStyle: _textFiledTheme?.hintTextStyle ??
                                  IsmChatStyles.w400Black12,
                              fillColor: _textFiledTheme?.backgroundColor ??
                                  IsmChatConfig.chatTheme.backgroundColor,
                              contentPadding: IsmChatResponsive.isWeb(context)
                                  ? IsmChatDimens.edgeInsets12
                                  : IsmChatDimens.edgeInsets8,
                              prefixIcon: IsmChatResponsive.isWeb(context)
                                  ? null
                                  : (_props.isEmojiEnabled
                                      ? _ThreadEmojiButton(
                                          controller: controller,
                                          color: _textFiledTheme?.emojiColor,
                                        )
                                      : null),
                              enabledBorder: OutlineInputBorder(
                                borderRadius:
                                    BorderRadius.circular(IsmChatDimens.twenty),
                                borderSide: const BorderSide(
                                  color: Colors.transparent,
                                ),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius:
                                    BorderRadius.circular(IsmChatDimens.twenty),
                                borderSide: const BorderSide(
                                  color: Colors.transparent,
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (_props.showAttachments &&
                            !controller.isEditing &&
                            !IsmChatResponsive.isWeb(context))
                          // Part of the field for onTapOutside: otherwise
                          // pressing it hides the keyboard before the tap
                          // opens the panel, and the composer dips.
                          const TextFieldTapRegion(
                            child: _ThreadAttachmentIcon(),
                          ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                _ThreadMicOrSendButton(
                  controller: controller,
                  audioEnabled:
                      _props.isAudioMessageEnabled && !controller.isEditing,
                ),
                IsmChatDimens.boxWidth4,
              ],
            ],
          ),
          if (_props.showAlsoSendToChannel) ...[
            IsmChatDimens.boxHeight4,
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 15.0),
              child: InkWell(
                key: const Key('ism-thread-also-send-toggle'),
                onTap: () => controller.alsoSendToChannel =
                    !controller.alsoSendToChannel,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: IsmChatDimens.twenty,
                      height: IsmChatDimens.twenty,
                      child: Checkbox(
                        value: controller.alsoSendToChannel,
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        onChanged: (value) =>
                            controller.alsoSendToChannel = value ?? false,
                      ),
                    ),
                    IsmChatDimens.boxWidth8,
                    Text(
                      _props.alsoSendToChannelLabel ??
                          IsmChatStrings.threadAlsoSendToChannel,
                      style: threadTheme.alsoSendToChannelLabelStyle,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  void _sendText() => unawaited(controller.sendReply());

  /// Same layout as [IsmChatMessageField] voice capture (no bordered box).
  Widget _recordingBar(
    BuildContext context,
    IsmChatTextFiledTheme textFieldTheme,
  ) =>
      Container(
        width: MediaQuery.of(context).size.width * 0.8,
        padding: IsmChatDimens.edgeInsets20,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            IsmChatTapHandler(
              onTap: () => unawaited(controller.recordDelete()),
              child: Icon(
                Icons.delete_outlined,
                size: IsmChatDimens.thirty,
                color: IsmChatConfig.chatTheme.primaryColor ??
                    IsmChatColors.blackColor,
              ),
            ),
            IsmChatDimens.boxWidth12,
            IsmChatTapHandler(
              onTap: () => unawaited(controller.recordPlayPauseVoice()),
              child: Icon(
                controller.isRecordPlay
                    ? Icons.pause_circle_outline_outlined
                    : Icons.play_circle_outline_outlined,
                size: IsmChatDimens.thirty,
                color: IsmChatConfig.chatTheme.primaryColor ??
                    IsmChatColors.blackColor,
              ),
            ),
            IsmChatDimens.boxWidth12,
            const Icon(
              Icons.radio_button_checked_outlined,
              color: Colors.red,
            ),
            IsmChatDimens.boxWidth32,
            Text(
              controller.recordingSeconds.getTimerRecord,
              style: textFieldTheme.recordingTimerTextStyle,
            ),
          ],
        ),
      );

}

class _ThreadEmojiButton extends StatelessWidget {
  const _ThreadEmojiButton({
    required this.controller,
    this.color,
  });

  final IsmChatThreadController controller;
  final Color? color;

  @override
  Widget build(BuildContext context) => Obx(
        () => IconButton(
          key: const Key('ism-thread-emoji-button'),
          color: color ?? IsmChatConfig.chatTheme.primaryColor,
          icon: AnimatedSwitcher(
            duration: IsmChatConfig.animationDuration,
            transitionBuilder: (child, animation) => ScaleTransition(
              scale: animation,
              child: child,
            ),
            child: controller.showEmojiBoard
                // Fixed keys: the icon only animates when it changes.
                ? const Icon(
                    Icons.keyboard_rounded,
                    key: ValueKey('ism-thread-emoji-keyboard-icon'),
                  )
                : IsmChatProperties.chatPageProperties.emojiIcon ??
                    const Icon(
                      Icons.emoji_emotions_rounded,
                      key: ValueKey('ism-thread-emoji-smile-icon'),
                    ),
          ),
          onPressed: () {
            final conv = controller.conversation;
            if (!(conv?.isChattingAllowed == true)) {
              if (IsmChatUtility.chatPageControllerRegistered) {
                IsmChatUtility.chatPageController.showDialogCheckBlockUnBlock();
              }
              return;
            }
            controller.toggleEmojiBoard();
          },
        ),
      );
}

/// Mobile attach control — same [IsmChatTextFiledTheme.attchmentColor] path
/// as [IsmChatMessageField]. Opens the inline attachment panel; while it is
/// open the icon becomes a keyboard that brings the keyboard back.
class _ThreadAttachmentIcon extends StatelessWidget {
  const _ThreadAttachmentIcon();

  @override
  Widget build(BuildContext context) {
    final threadController = Get.find<IsmChatThreadController>();
    return Obx(
      () => IconButton(
        key: const Key('ism-thread-attach-button'),
        onPressed: () =>
            unawaited(threadController.onAttachmentButtonPressed(context)),
        color: IsmChatConfig.chatTheme.chatPageTheme?.textFiledTheme
                ?.attchmentColor ??
            IsmChatConfig.chatTheme.primaryColor,
        icon: AnimatedSwitcher(
          duration: IsmChatConfig.animationDuration,
          transitionBuilder: (child, animation) => ScaleTransition(
            scale: animation,
            child: child,
          ),
          child: threadController.showAttachmentBoard
              ? const Icon(
                  Icons.keyboard_rounded,
                  key: ValueKey('ism-thread-attach-keyboard-icon'),
                )
              : const Icon(
                  Icons.attach_file_rounded,
                  key: ValueKey('ism-thread-attach-clip-icon'),
                ),
        ),
      ),
    );
  }
}

class _ThreadWebAttachButton extends StatelessWidget {
  const _ThreadWebAttachButton({required this.controller});

  final IsmChatThreadController controller;

  @override
  Widget build(BuildContext context) => IconButton(
        onPressed: () {
          if (!IsmChatUtility.chatPageControllerRegistered) return;
          controller.syncSendTarget();
          unawaited(
            IsmChatUtility.chatPageController.openAttachmentPicker(context),
          );
        },
        color: IsmChatColors.whiteColor,
        icon: const Icon(Icons.attach_file_rounded),
      );
}

class _ThreadMicOrSendButton extends StatelessWidget {
  const _ThreadMicOrSendButton({
    required this.controller,
    required this.audioEnabled,
  });

  final IsmChatThreadController controller;
  final bool audioEnabled;

  @override
  Widget build(BuildContext context) {
    final sendTheme = IsmChatConfig.chatTheme.chatPageTheme?.sendButtonTheme;
    final bg =
        sendTheme?.backgroundColor ?? IsmChatConfig.chatTheme.primaryColor;
    final iconColor = sendTheme?.iconColor ?? IsmChatColors.whiteColor;

    return Obx(
      () => Container(
        decoration: BoxDecoration(shape: BoxShape.circle, color: bg),
        child: IconButton(
          key: const Key('ism-thread-send-button'),
          onPressed: controller.isSending
              ? null
              : () => unawaited(_onPressed(context)),
          icon: controller.isSending
              ? SizedBox(
                  height: IsmChatDimens.twenty,
                  width: IsmChatDimens.twenty,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: iconColor,
                  ),
                )
              : AnimatedSwitcher(
                  duration: IsmChatConfig.animationDuration,
                  transitionBuilder: (child, animation) => ScaleTransition(
                    scale: animation,
                    child: child,
                  ),
                  child: controller.showComposerSendButton
                      ? Icon(
                          Icons.send_rounded,
                          key: const ValueKey('send'),
                          color: iconColor,
                        )
                      : audioEnabled
                          ? Icon(
                              Icons.mic_rounded,
                              key: const ValueKey('mic'),
                              color: iconColor,
                            )
                          : Icon(
                              Icons.send_rounded,
                              key: const ValueKey('send-fallback'),
                              color: iconColor,
                            ),
                ),
        ),
      ),
    );
  }

  Future<void> _onPressed(BuildContext context) async {
    if (!IsmChatUtility.chatPageControllerRegistered) {
      if (controller.replyController.text.trim().isNotEmpty) {
        await controller.sendReply();
      }
      return;
    }
    final page = IsmChatUtility.chatPageController;
    final conv = controller.conversation;
    if (!(conv?.isChattingAllowed == true) || conv?.isBlockedByMe == true) {
      page.showDialogCheckBlockUnBlock();
      return;
    }

    if (controller.showComposerSendButton) {
      if (controller.isEnableRecordingAudio) {
        await _finishRecordingAndSend(page);
      } else if (controller.replyController.text.trim().isNotEmpty) {
        await controller.sendReply();
      }
      return;
    }

    if (!audioEnabled) return;

    if (controller.showEmojiBoard) {
      controller.toggleEmojiBoard(false, false);
    }
    if (controller.showAttachmentBoard) {
      controller.closeAttachmentBoard();
    }

    final mediaContext =
        IsmChatConfig.kNavigatorKey.currentContext ?? IsmChatConfig.context;
    if (!(await IsmChatProperties.chatPageProperties.isSendMediaAllowed
            ?.call(mediaContext, conv) ??
        true)) {
      return;
    }

    var allowPermission = false;
    if (kIsWeb) {
      final state = await IsmChatBlob.checkPermission('microphone');
      if (state == 'prompt') {
        unawaited(
          Get.dialog(
            IsmChatAlertDialogBox(
              title: IsmChatStrings.micePermission,
              body: IsmChatStrings.micePermissionBody,
              tone: IsmChatDialogTone.warning,
              icon: Icons.mic_none_rounded,
              cancelLabel: IsmChatStrings.okay,
            ),
          ),
        );
        await page.recordVoice.hasPermission();
        return;
      } else if (state == 'denied') {
        await Get.dialog(
          IsmChatAlertDialogBox(
            title: IsmChatStrings.micePermissionBlock,
            body: IsmChatStrings.micePermissionBlockBody,
            tone: IsmChatDialogTone.warning,
            icon: Icons.mic_off_outlined,
            cancelLabel: IsmChatStrings.okay,
          ),
        );
        return;
      } else {
        allowPermission = true;
      }
    } else if (await page.recordVoice.hasPermission()) {
      allowPermission = true;
    }

    if (!allowPermission) return;

    controller.syncSendTarget();
    controller.beginRecordingUi();

    String? audioPath;
    if (!kIsWeb) {
      final dir = await getApplicationDocumentsDirectory();
      audioPath = p.join(
        dir.path,
        'audio_thread_${DateTime.now().millisecondsSinceEpoch}.m4a',
      );
    } else {
      audioPath = 'audio_thread_${DateTime.now().millisecondsSinceEpoch}.m4a';
    }

    // `start` throws when the mic is busy (a call, another app).
    try {
      if (!kIsWeb) {
        const encoder = AudioEncoder.aacLc;
        if (!await page.isEncoderSupported(encoder)) {
          controller.cancelRecordingUi();
          return;
        }
        const config = RecordConfig(encoder: encoder, numChannels: 1);
        await page.recordVoice.start(config, path: audioPath);
      } else {
        await page.recordVoice.start(
          const RecordConfig(encoder: AudioEncoder.wav),
          path: audioPath,
        );
      }
    } catch (e, st) {
      IsmChatLog.error('Starting thread voice recording failed: $e', st);
      controller.cancelRecordingUi();
    }
  }

  Future<void> _finishRecordingAndSend(IsmChatPageController page) async {
    final secondsCaptured = controller.recordingSeconds;
    var audioPath = '';
    try {
      audioPath = await page.recordVoice.stop() ?? '';
    } catch (e, st) {
      IsmChatLog.error('Stopping thread voice recording failed: $e', st);
    }
    controller.cancelRecordingUi();
    if (audioPath.isEmpty) return;

    final sendContext =
        IsmChatConfig.kNavigatorKey.currentContext ?? IsmChatConfig.context;
    final audioAllowed = await IsmChatProperties
        .chatPageProperties.messageAllowedConfig
        .shouldAllowOutboundSend(
      context: sendContext,
      conversation: controller.conversation,
      customType: IsmChatCustomMessageType.audio,
      messageText: '',
    );
    if (!audioAllowed) return;

    WebMediaModel? webMediaModel;
    final duration = Duration(seconds: secondsCaptured);

    if (kIsWeb) {
      final bytes = await IsmChatUtility.fetchBytesFromBlobUrl(audioPath);
      webMediaModel = WebMediaModel(
        platformFile: IsmchPlatformFile(
          name: '${DateTime.now().millisecondsSinceEpoch}.mp3',
          size: bytes.length,
          bytes: bytes,
          path: audioPath,
          extension: 'mp3',
        ),
        isVideo: false,
        dataSize: await IsmChatUtility.bytesToSize(bytes),
        duration: duration,
      );
    }

    final audioFileBytes = kIsWeb
        ? (webMediaModel?.platformFile.size ?? 0)
        : await File(audioPath).length();
    final sizeAllowed =
        await IsmChatStorageQuotaGuard.ensureAttachmentSizeAllowed(
      fileBytes: audioFileBytes,
    );
    if (!sizeAllowed) return;

    controller.syncSendTarget();
    final conv = controller.conversation;
    page.sendAudio(
      webMediaModel: webMediaModel,
      path: audioPath,
      conversationId: conv?.conversationId ?? controller.conversationId,
      userId: conv?.opponentDetails?.userId ?? '',
      duration: Duration(seconds: secondsCaptured),
    );
  }
}
