import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/utilities/blob_io.dart'
    if (dart.library.html) 'package:isometrik_chat_flutter/src/utilities/blob_html.dart';
import 'package:isometrik_chat_flutter/src/widgets/composer_buttons.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

/// Composer at the bottom of the thread panel.
///
/// Visual parity with [IsmChatMessageField]: chat text-field theme, WhatsApp
/// mobile layout ([+] field·emoji [camera] mic/send), web emoji/attach chips,
/// voice-note chrome, and [IsmChatPageProperties.composerIcons].
/// The emoji / GIF panel lives in [IsmChatThreadView] below this widget
/// ([IsmChatComposerEmojiBoard]), matching the channel layout.
class IsmChatThreadComposer extends StatelessWidget {
  const IsmChatThreadComposer({required this.controller, super.key});

  final IsmChatThreadController controller;

  IsmChatThreadProperties get _props => IsmChatProperties.threadProperties;

  /// Host label, else Slack's wording for the chat kind: "Also send as direct
  /// message" in a 1:1, "Also send to group" in a group.
  String get _alsoSendLabel =>
      _props.alsoSendToChannelLabel ??
      (controller.conversation?.isGroup == true
          ? IsmChatStrings.threadAlsoSendToGroup
          : IsmChatStrings.threadAlsoSendAsDirectMessage);

  @override
  Widget build(BuildContext context) {
    final threadTheme = IsmChatThemeResolver.threadFromConfig(context);
    // Same resolved composer theme as [IsmChatMessageField].
    final textFieldTheme = IsmChatThemeResolver.textFieldFromConfig(context);
    final fieldRadius =
        BorderRadius.circular(textFieldTheme.borderRadius ?? _M.borderRadius);
    final hostField = IsmChatConfig.chatTheme.chatPageTheme?.textFiledTheme;
    final noBorder = OutlineInputBorder(
      borderRadius: fieldRadius,
      borderSide: const BorderSide(color: Colors.transparent),
    );
    return Obx(
      () {
        final isWeb = IsmChatResponsive.isWeb(context);
        final isRecording = controller.isEnableRecordingAudio;
        final showAttachButton = !isWeb &&
            _props.showAttachments &&
            !controller.isEditing &&
            IsmChatProperties.chatPageProperties.attachments.isNotEmpty;
        final showCameraButton = !isWeb &&
            _props.showAttachments &&
            !controller.isEditing &&
            IsmChatProperties.chatPageProperties.attachments
                .contains(IsmChatAttachmentType.camera);
        return Column(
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
          Padding(
            padding: isWeb || isRecording
                ? EdgeInsets.zero
                : const EdgeInsets.symmetric(vertical: _M.barVerticalPadding),
            child: Row(
            mainAxisSize: MainAxisSize.max,
            // Buttons sit on the last line while the field grows.
            crossAxisAlignment: isWeb || isRecording
                ? CrossAxisAlignment.center
                : CrossAxisAlignment.end,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (isRecording) ...[
                Expanded(child: _recordingBar(context, textFieldTheme)),
              ] else ...[
                if (isWeb) ...[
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
                ] else if (showAttachButton)
                  // Part of the field for onTapOutside: otherwise pressing it
                  // hides the keyboard before the tap opens the panel, and
                  // the composer dips.
                  TextFieldTapRegion(
                    child: _ThreadAttachmentIcon(textFieldTheme.attchmentColor),
                  )
                else if (!isWeb)
                  const SizedBox(width: _M.leadingPaddingWithoutAttach),
                // Keyed: the attach / camera slots around it change type when
                // editing starts, and an unkeyed field would be rebuilt from
                // scratch (keyboard drops and reopens: flicker).
                Expanded(
                  key: const ValueKey('ism-thread-composer-field-slot'),
                  child: Container(
                    margin: isWeb
                        ? IsmChatDimens.edgeInsets4.copyWith(
                            bottom: controller.replyTo != null
                                ? IsmChatDimens.twelve
                                : IsmChatDimens.eight,
                          )
                        : const EdgeInsets.symmetric(
                            vertical: _M.fieldVerticalInset,
                          ),
                    decoration: BoxDecoration(
                      // Width 0 = hairline (one device pixel).
                      border: Border.all(
                        color:
                            textFieldTheme.borderColor ?? _M.lightBorderColor,
                        width: textFieldTheme.borderWidth ?? 0,
                      ),
                      borderRadius: fieldRadius,
                      color: textFieldTheme.backgroundColor ??
                          IsmChatConfig.chatTheme.backgroundColor,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Inside the field box, above the text, once the
                        // user starts typing. Not offered while editing: an
                        // edit does not re-send.
                        if (_props.showAlsoSendToChannel &&
                            !controller.isEditing)
                          ValueListenableBuilder<TextEditingValue>(
                            valueListenable: controller.replyController,
                            builder: (context, value, _) =>
                                value.text.trim().isEmpty
                                    ? const SizedBox.shrink()
                                    : Obx(() => _alsoSendToggle(threadTheme)),
                          ),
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
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                        Expanded(
                          child: TextField(
                            key: const Key('ism-thread-composer-field'),
                            controller: controller.replyController,
                            focusNode: controller.replyFocusNode,
                            minLines: 1,
                            maxLines: 4,
                            textCapitalization: TextCapitalization.sentences,
                            // Mobile: WhatsApp 16/20 unless the host set a
                            // style (search bars keep the shared default).
                            style: isWeb
                                ? textFieldTheme.inputTextStyle
                                : hostField?.inputTextStyle ??
                                    _composerText(textFieldTheme.inputTextStyle),
                            textAlignVertical:
                                isWeb ? null : TextAlignVertical.center,
                            // Host value, else host primary.
                            cursorColor: IsmChatConfig.chatTheme.chatPageTheme
                                    ?.textFiledTheme?.cursorColor ??
                                IsmChatConfig.chatTheme.primaryColor,
                            onSubmitted: (_) => _sendText(),
                            onTap: controller.onReplyFieldTap,
                            onTapOutside: (_) => IsmChatUtility.hideKeyboard(),
                            onChanged: controller.handleComposerTextChanged,
                            decoration: InputDecoration(
                              // Empty by default, like the chat composer.
                              hintText: _props.composerHintText,
                              // A long hint must not make the field taller.
                              hintMaxLines: 1,
                              hintStyle: isWeb
                                  ? textFieldTheme.hintTextStyle ??
                                      IsmChatStyles.w400Black12
                                  : hostField?.hintTextStyle ??
                                      _composerText(
                                        textFieldTheme.hintTextStyle,
                                      ),
                              fillColor: textFieldTheme.backgroundColor ??
                                  IsmChatConfig.chatTheme.backgroundColor,
                              isDense: !isWeb,
                              contentPadding: isWeb
                                  ? IsmChatDimens.edgeInsets12
                                  : textFieldTheme.contentPadding ??
                                      _M.contentPadding,
                              // One line = the 32 field (and mic/send).
                              constraints: isWeb
                                  ? null
                                  : const BoxConstraints(
                                      minHeight: _M.fieldHeight,
                                    ),
                              enabledBorder: noBorder,
                              focusedBorder: noBorder,
                            ),
                          ),
                        ),
                        if (!isWeb && _props.isEmojiEnabled)
                          // Hidden while typing (WhatsApp), but kept while the
                          // emoji panel is open: it is the way back to the
                          // keyboard.
                          ValueListenableBuilder<TextEditingValue>(
                            valueListenable: controller.replyController,
                            builder: (context, value, _) => Obx(
                              // Read the Rx first: Obx must always observe it.
                              () => !controller.showEmojiBoard &&
                                      value.text.trim().isNotEmpty
                                  ? const SizedBox.shrink()
                                  // Same tap region reason as the attach
                                  // button.
                                  : TextFieldTapRegion(
                                      child: _ThreadEmojiButton(
                                        controller: controller,
                                        color: textFieldTheme.emojiColor,
                                        inField: true,
                                      ),
                                    ),
                            ),
                          ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                if (showCameraButton)
                  // WhatsApp hides the camera while there is text.
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: controller.replyController,
                    builder: (context, value, _) => AnimatedSwitcher(
                      duration: IsmChatConfig.animationDuration,
                      transitionBuilder: (child, animation) => SizeTransition(
                        sizeFactor: animation,
                        axis: Axis.horizontal,
                        child: FadeTransition(opacity: animation, child: child),
                      ),
                      child: value.text.trim().isEmpty
                          ? Row(
                              key: const ValueKey('ism-thread-camera-visible'),
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const SizedBox(width: _M.cameraLeadingGap),
                                _ThreadCameraButton(
                                  controller: controller,
                                  color: textFieldTheme.cameraColor,
                                ),
                                const SizedBox(width: _M.cameraTrailingGap),
                              ],
                            )
                          : const SizedBox(
                              key: ValueKey('ism-thread-camera-hidden'),
                              width: _M.fieldToSendGap,
                            ),
                    ),
                  )
                else if (!isWeb)
                  const SizedBox(width: _M.fieldToSendGap),
              ],
              _ThreadMicOrSendButton(
                controller: controller,
                audioEnabled:
                    _props.isAudioMessageEnabled && !controller.isEditing,
              ),
              if (isWeb)
                IsmChatDimens.boxWidth4
              else
                const SizedBox(width: _M.trailingPadding),
            ],
          ),
          ),
        ],
      );
      },
    );
  }

  /// "Also send as direct message" / "Also send to group" checkbox, inset to
  /// line up with the text below it.
  ///
  /// Part of the field for onTapOutside: otherwise ticking it hides the
  /// keyboard mid-reply.
  Widget _alsoSendToggle(IsmChatThreadTheme threadTheme) => TextFieldTapRegion(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            _M.contentPadding.left,
            IsmChatDimens.eight,
            _M.contentPadding.right,
            0,
          ),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: InkWell(
              key: const Key('ism-thread-also-send-toggle'),
              onTap: () =>
                  controller.alsoSendToChannel = !controller.alsoSendToChannel,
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
                  Flexible(
                    child: Text(
                      _alsoSendLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: threadTheme.alsoSendToChannelLabelStyle,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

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
    this.inField = false,
  });

  final IsmChatThreadController controller;
  final Color? color;

  /// Mobile: flush right inside the field, WhatsApp size. Web: chip button.
  final bool inField;

  void _onPressed() {
    final conv = controller.conversation;
    if (!(conv?.isChattingAllowed == true)) {
      if (IsmChatUtility.chatPageControllerRegistered) {
        IsmChatUtility.chatPageController.showDialogCheckBlockUnBlock();
      }
      return;
    }
    controller.toggleEmojiBoard();
  }

  @override
  Widget build(BuildContext context) => Obx(() {
        final icon = AnimatedSwitcher(
            duration: IsmChatConfig.animationDuration,
            transitionBuilder: (child, animation) => ScaleTransition(
              scale: animation,
              child: child,
            ),
            child: controller.showEmojiBoard
                // Fixed keys: the icon only animates when it changes.
                ? KeyedSubtree(
                    key: const ValueKey('ism-thread-emoji-keyboard-icon'),
                    child: _icons.keyboardIcon,
                  )
                : KeyedSubtree(
                    key: const ValueKey('ism-thread-emoji-smile-icon'),
                    child: _icons.emojiIcon(
                      IsmChatProperties.chatPageProperties.emojiIcon,
                    ),
                  ),
        );
        if (inField) {
          return IsmChatComposerIconButton(
            key: const Key('ism-thread-emoji-button'),
            onTap: _onPressed,
            width: _M.emojiWidth,
            height: _M.fieldHeight,
            iconSize: _M.emojiIconSize,
            color: color ?? IsmChatConfig.chatTheme.primaryColor,
            semanticLabel: 'Emoji',
            icon: icon,
          );
        }
        return IconButton(
          key: const Key('ism-thread-emoji-button'),
          color: color ?? IsmChatConfig.chatTheme.primaryColor,
          icon: icon,
          onPressed: _onPressed,
        );
      });
}

/// Mobile attach control left of the field — same
/// [IsmChatTextFiledTheme.attchmentColor] path as [IsmChatMessageField].
/// Opens the inline attachment panel; while it is open the icon becomes a
/// keyboard that brings the keyboard back.
class _ThreadAttachmentIcon extends StatelessWidget {
  const _ThreadAttachmentIcon(this.color);

  final Color? color;

  @override
  Widget build(BuildContext context) {
    final threadController = Get.find<IsmChatThreadController>();
    return Obx(
      () => IsmChatComposerIconButton(
        key: const Key('ism-thread-attach-button'),
        onTap: () =>
            unawaited(threadController.onAttachmentButtonPressed(context)),
        width: _M.attachWidth,
        height: _M.rowHeight,
        iconSize: _M.attachIconSize,
        color: color ?? IsmChatConfig.chatTheme.primaryColor,
        semanticLabel: 'Attach',
        icon: AnimatedSwitcher(
          duration: IsmChatConfig.animationDuration,
          transitionBuilder: (child, animation) => ScaleTransition(
            scale: animation,
            child: child,
          ),
          child: threadController.showAttachmentBoard
              ? KeyedSubtree(
                  key: const ValueKey('ism-thread-attach-keyboard-icon'),
                  child: _icons.keyboardIcon,
                )
              : KeyedSubtree(
                  key: const ValueKey('ism-thread-attach-clip-icon'),
                  child: _icons.attachmentIcon,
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
        icon: _icons.attachment ?? const Icon(Icons.attach_file_rounded),
      );
}

/// Mobile camera shortcut between the field and the mic. The composer hides
/// it while the reply field has text.
class _ThreadCameraButton extends StatelessWidget {
  const _ThreadCameraButton({
    required this.controller,
    this.color,
  });

  final IsmChatThreadController controller;
  final Color? color;

  @override
  Widget build(BuildContext context) => IsmChatComposerIconButton(
        key: const Key('ism-thread-camera-button'),
        onTap: () => unawaited(controller.onCameraButtonPressed(context)),
        width: _M.cameraWidth,
        height: _M.rowHeight,
        iconSize: _M.cameraIconSize,
        color: color ?? IsmChatConfig.chatTheme.primaryColor,
        semanticLabel: 'Camera',
        icon: _icons.cameraIcon,
      );
}

IsmChatComposerIcons get _icons =>
    IsmChatProperties.chatPageProperties.composerIcons;

/// SDK composer text at WhatsApp's 16 on a 20 line.
TextStyle _composerText(TextStyle? base) => (base ?? const TextStyle()).copyWith(
      fontSize: _M.inputFontSize,
      height: _M.inputLineHeight,
    );

typedef _M = IsmChatComposerMetrics;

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

    return Obx(() {
      final onTap =
          controller.isSending ? null : () => unawaited(_onPressed(context));
      final icon = controller.isSending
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
              child: controller.showComposerSendButton || !audioEnabled
                  ? KeyedSubtree(
                      key: const ValueKey('send'),
                      child: _icons.sendIcon,
                    )
                  : KeyedSubtree(
                      key: const ValueKey('mic'),
                      child: _icons.micIcon,
                    ),
            );
      if (!IsmChatResponsive.isWeb(context)) {
        // WhatsApp: 32 circle, centred in the 44 row.
        return IsmChatComposerRoundButton(
          key: const Key('ism-thread-send-button'),
          onTap: onTap,
          backgroundColor: bg,
          iconColor: iconColor,
          semanticLabel: controller.showComposerSendButton || !audioEnabled
              ? 'Send'
              : 'Voice message',
          child: icon,
        );
      }
      return Container(
        decoration: BoxDecoration(shape: BoxShape.circle, color: bg),
        child: IconButton(
          key: const Key('ism-thread-send-button'),
          color: iconColor,
          onPressed: onTap,
          icon: icon,
        ),
      );
    });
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
          IsmChatContextWidget.showDialogContext(
            content: IsmChatAlertDialogBox(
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
        await IsmChatContextWidget.showDialogContext(
          content: IsmChatAlertDialogBox(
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
