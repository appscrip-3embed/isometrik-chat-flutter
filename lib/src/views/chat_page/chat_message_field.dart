import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/utilities/blob_io.dart'
    if (dart.library.html) 'package:isometrik_chat_flutter/src/utilities/blob_html.dart';
import 'package:isometrik_chat_flutter/src/widgets/composer_buttons.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

class SendMessageIntent extends Intent {
  const SendMessageIntent();
}

class IsmChatMessageField extends StatelessWidget {
  const IsmChatMessageField({
    super.key,
  });

  @override
  Widget build(BuildContext context) => GetX<IsmChatPageController>(
        tag: IsmChat.i.chatPageTag,
        builder: (controller) {
          var messageBody = controller.getMessageBody(controller.replayMessage);
          final textFieldTheme =
              IsmChatThemeResolver.textFieldFromConfig(context);
          final isWeb = IsmChatResponsive.isWeb(context);
          final props = IsmChatProperties.chatPageProperties;
          final fieldRadius = BorderRadius.circular(
              textFieldTheme.borderRadius ?? _M.borderRadius);
          // WhatsApp layout (mobile): [+] (field · emoji) [camera] (mic/send).
          // Sizes and gaps: [IsmChatComposerMetrics].
          final showAttachButton =
              !isWeb && !controller.isEditing && props.attachments.isNotEmpty;
          final showCameraButton = !isWeb &&
              !controller.isEditing &&
              props.attachments.contains(IsmChatAttachmentType.camera);
          return Padding(
            padding: isWeb || controller.isEnableRecordingAudio
                ? EdgeInsets.zero
                : const EdgeInsets.symmetric(vertical: _M.barVerticalPadding),
            child: Row(
              mainAxisSize: MainAxisSize.max,
              // Buttons sit on the last line while the field grows.
              crossAxisAlignment: isWeb || controller.isEnableRecordingAudio
                  ? CrossAxisAlignment.center
                  : CrossAxisAlignment.end,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (controller.isEnableRecordingAudio) ...[
                  Expanded(
                    child: Container(
                      width: MediaQuery.sizeOf(context).width * 0.8,
                      padding: IsmChatDimens.edgeInsets20,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          IsmChatTapHandler(
                            onTap: () {
                              controller.recordDelete();
                            },
                            child: Icon(
                              Icons.delete_outlined,
                              size: IsmChatDimens.thirty,
                              color: IsmChatConfig.chatTheme.primaryColor ??
                                  IsmChatColors.blackColor,
                            ),
                          ),
                          IsmChatDimens.boxWidth12,
                          IsmChatTapHandler(
                            onTap: () async {
                              await controller.recordPlayPauseVoice();
                            },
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
                            controller.seconds.getTimerRecord,
                            style: textFieldTheme.recordingTimerTextStyle,
                          ),
                        ],
                      ),
                    ),
                  ),
                ] else ...[
                  if (isWeb) ...[
                    if (props.textFieldActions != null) ...[
                      props.textFieldActions ?? IsmChatDimens.box0,
                    ],
                    IsmChatDimens.boxWidth8,
                    if (props.features.contains(IsmChatFeature.emojiIcon)) ...[
                      Container(
                        margin: IsmChatDimens.edgeInsetsBottom4,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: IsmChatConfig.chatTheme.primaryColor,
                        ),
                        child: const _EmojiButton(IsmChatColors.whiteColor),
                      )
                    ],
                    IsmChatDimens.boxWidth8,
                    if (props.attachments.isNotEmpty)
                      Container(
                        margin: IsmChatDimens.edgeInsetsBottom4,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: IsmChatConfig.chatTheme.primaryColor,
                        ),
                        child: _AttachmentIconForWeb(
                          IsmChatConfig.chatTheme.primaryColor,
                        ),
                      ),
                    IsmChatDimens.boxWidth2,
                  ] else if (showAttachButton)
                    _AttachmentIcon(textFieldTheme.attchmentColor)
                  else
                    const SizedBox(width: _M.leadingPaddingWithoutAttach),
                  // Keyed: the attach / camera slots around it change type
                  // when editing starts, and an unkeyed field would be rebuilt
                  // from scratch (keyboard drops and reopens: flicker).
                  Expanded(
                    key: const ValueKey('ism-composer-field-slot'),
                    child: Shortcuts(
                      shortcuts: {
                        LogicalKeySet(
                          LogicalKeyboardKey.enter,
                        ): const SendMessageIntent(),
                      },
                      child: Actions(
                        actions: {
                          SendMessageIntent: CallbackAction<SendMessageIntent>(
                              onInvoke: (SendMessageIntent intent) async {
                            if (controller.showSendButton) {
                              await controller.trySendTextFromComposer();
                            }
                            return null;
                          }),
                        },
                        child: Focus(
                          autofocus: true,
                          child: Container(
                            margin: isWeb
                                ? IsmChatDimens.edgeInsets4.copyWith(
                                    bottom: controller.isreplying ||
                                            controller.isEditing
                                        ? IsmChatDimens.twelve
                                        : IsmChatDimens.eight)
                                : const EdgeInsets.symmetric(
                                    vertical: _M.fieldVerticalInset,
                                  ),
                            decoration: BoxDecoration(
                              // Width 0 = hairline (one device pixel).
                              border: Border.all(
                                color: textFieldTheme.borderColor ??
                                    _M.lightBorderColor,
                                width: textFieldTheme.borderWidth ?? 0,
                              ),
                              borderRadius: fieldRadius,
                              color: textFieldTheme.backgroundColor ??
                                  IsmChatConfig.chatTheme.backgroundColor,
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (controller.isEditing)
                                  IsmChatComposerEditBar(
                                    onDismiss: controller.cancelEditMessage,
                                  ),
                                if (controller.isreplying &&
                                    controller.replayMessage != null)
                                  IsmChatComposerReplyBar(
                                    parentMessage: controller.replayMessage!,
                                    messageBody: messageBody,
                                    conversation: controller.conversation,
                                    onDismiss: () =>
                                        controller.isreplying = false,
                                  ),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Expanded(
                                      child: _composerTextField(
                                        context,
                                        controller,
                                        textFieldTheme,
                                        fieldRadius,
                                        isWeb,
                                      ),
                                    ),
                                    if (!isWeb) ...[
                                      if (!controller.isEditing &&
                                          props.messageFieldSuffix != null)
                                        props.messageFieldSuffix!(
                                          context,
                                          controller.conversation,
                                          controller.conversation
                                                  ?.isChattingAllowed ==
                                              true,
                                        ) ??
                                            IsmChatDimens.box0,
                                      if (props.features
                                          .contains(IsmChatFeature.emojiIcon))
                                        _EmojiButton(
                                          textFieldTheme.emojiColor,
                                          inField: true,
                                        ),
                                    ],
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (showCameraButton)
                    // WhatsApp hides the camera while there is text.
                    ValueListenableBuilder<TextEditingValue>(
                      valueListenable: controller.chatInputController,
                      builder: (context, value, _) => AnimatedSwitcher(
                        duration: IsmChatConfig.animationDuration,
                        transitionBuilder: (child, animation) =>
                            SizeTransition(
                          sizeFactor: animation,
                          axis: Axis.horizontal,
                          child: FadeTransition(
                            opacity: animation,
                            child: child,
                          ),
                        ),
                        child: value.text.isEmpty
                            ? Row(
                                key: const ValueKey('ism-camera-visible'),
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const SizedBox(width: _M.cameraLeadingGap),
                                  _CameraButton(textFieldTheme.cameraColor),
                                  const SizedBox(width: _M.cameraTrailingGap),
                                ],
                              )
                            : const SizedBox(
                                key: ValueKey('ism-camera-hidden'),
                                width: _M.fieldToSendGap,
                              ),
                      ),
                    )
                  else if (!isWeb)
                    const SizedBox(width: _M.fieldToSendGap),
                ],
                const _MicOrSendButton(),
                if (isWeb)
                  IsmChatDimens.boxWidth4
                else
                  const SizedBox(width: _M.trailingPadding),
              ],
            ),
          );
        },
      );

  Widget _composerTextField(
    BuildContext context,
    IsmChatPageController controller,
    IsmChatTextFiledTheme textFieldTheme,
    BorderRadius fieldRadius,
    bool isWeb,
  ) {
    final props = IsmChatProperties.chatPageProperties;
    final noBorder = OutlineInputBorder(
      borderRadius: fieldRadius,
      borderSide: const BorderSide(color: Colors.transparent),
    );
    return TextFormField(
      autovalidateMode: AutovalidateMode.onUserInteraction,
      inputFormatters: props.inputFormatters,
      // Pasting text relies on interactive selection & a context menu.
      // The message composer should support paste by default across
      // platforms, so we keep this enabled here.
      enableInteractiveSelection: true,
      // Android soft keyboards (Gboard / OxygenOS GIF tray) insert GIFs via
      // IME commitContent. Without this config the OS shows "This app does
      // not support GIFs here". Reuse: point onContentInserted at
      // IsmChatPageController.sendKeyboardInsertedContent.
      contentInsertionConfiguration: ContentInsertionConfiguration(
        allowedMimeTypes: const [
          'image/gif',
          'image/png',
          'image/jpeg',
          'image/webp',
        ],
        onContentInserted: (content) {
          // Note: try/catch around unawaited() only catches sync throws.
          // Await inside so paste/GIF insert failures are logged instead of
          // becoming silent Future errors.
          unawaited((() async {
            try {
              await controller.sendKeyboardInsertedContent(content);
            } catch (e, st) {
              IsmChatLog.error('Keyboard content insert failed: $e', st);
              IsmChatUtility.showToast('Unable to send media');
            }
          })());
        },
      ),
      contextMenuBuilder: (context, editableTextState) {
        final builder = props.contextMenuBuilder;
        if (builder != null) {
          return builder(context, editableTextState);
        }
        // Default adaptive menu (includes paste/copy/select-all as applicable).
        return AdaptiveTextSelectionToolbar.editableText(
          editableTextState: editableTextState,
        );
      },
      style: isWeb
          ? textFieldTheme.inputTextStyle
          : _mobileInputStyle(context),
      textAlignVertical: isWeb ? null : TextAlignVertical.center,
      maxLines: 4,
      minLines: 1,
      focusNode: controller.messageFocusNode,
      onTap: controller.onComposerFieldTap,
      controller: controller.chatInputController,
      // Host value, else host primary (not the resolved SDK default).
      cursorColor: IsmChatConfig
              .chatTheme.chatPageTheme?.textFiledTheme?.cursorColor ??
          IsmChatConfig.chatTheme.primaryColor,
      textCapitalization: TextCapitalization.sentences,
      decoration: InputDecoration(
        // Empty by default (WhatsApp); the host can set a placeholder.
        hintText: props.messageInputHintText,
        // A long or translated hint must not make the field taller.
        hintMaxLines: 1,
        hintStyle: isWeb
            ? textFieldTheme.hintTextStyle ?? IsmChatStyles.w400Black12
            : _mobileHintStyle(context),
        fillColor: textFieldTheme.backgroundColor ??
            IsmChatConfig.chatTheme.backgroundColor,
        isDense: !isWeb,
        contentPadding: isWeb
            ? IsmChatDimens.edgeInsets12
            : textFieldTheme.contentPadding ?? _M.contentPadding,
        // One line = the 32 field (and the round mic/send button).
        constraints: isWeb
            ? null
            : const BoxConstraints(minHeight: _M.fieldHeight),
        prefixIcon: isWeb ? null : props.loggedInUser,
        enabledBorder: noBorder,
        focusedBorder: noBorder,
      ),
      onChanged: controller.handleComposerTextChanged,
    );
  }

  /// Host [IsmChatTextFiledTheme.inputTextStyle], else the SDK style at
  /// WhatsApp's 16/20. Reads the host theme directly so the search bars,
  /// which share the resolved defaults, keep their own size.
  TextStyle _mobileInputStyle(BuildContext context) =>
      IsmChatConfig.chatTheme.chatPageTheme?.textFiledTheme?.inputTextStyle ??
      _composerText(
        IsmChatThemeResolver.textFieldFromConfig(context).inputTextStyle,
      );

  /// Same rule as [_mobileInputStyle] for the hint.
  TextStyle _mobileHintStyle(BuildContext context) =>
      IsmChatConfig.chatTheme.chatPageTheme?.textFiledTheme?.hintTextStyle ??
      _composerText(
        IsmChatThemeResolver.textFieldFromConfig(context).hintTextStyle,
      );
}

/// SDK composer text at WhatsApp's 16 on a 20 line.
TextStyle _composerText(TextStyle? base) => (base ?? const TextStyle()).copyWith(
      fontSize: _M.inputFontSize,
      height: _M.inputLineHeight,
    );

typedef _M = IsmChatComposerMetrics;

class _EmojiButton extends StatelessWidget {
  const _EmojiButton(this.color, {this.inField = false});
  final Color? color;

  /// Mobile: flush right inside the field, WhatsApp size. Web: chip button.
  final bool inField;

  @override
  Widget build(BuildContext context) => GetX<IsmChatPageController>(
        tag: IsmChat.i.chatPageTag,
        builder: (controller) {
          void onPressed() {
            if (!(controller.conversation?.isChattingAllowed == true)) {
              controller.showDialogCheckBlockUnBlock();
            } else {
              controller.toggleEmojiBoard();
            }
          }

          final icon = AnimatedSwitcher(
            duration: IsmChatConfig.animationDuration,
            transitionBuilder: (child, animation) => ScaleTransition(
              scale: animation,
              child: child,
            ),
            child: controller.showEmojiBoard
                // Fixed keys: the icon only animates when it changes.
                ? KeyedSubtree(
                    key: const ValueKey('ism-emoji-keyboard-icon'),
                    child: _icons.keyboardIcon,
                  )
                : KeyedSubtree(
                    key: const ValueKey('ism-emoji-smile-icon'),
                    child: _icons.emojiIcon(
                      IsmChatProperties.chatPageProperties.emojiIcon,
                    ),
                  ),
          );
          if (inField) {
            return IsmChatComposerIconButton(
              onTap: onPressed,
              width: _M.emojiWidth,
              height: _M.fieldHeight,
              iconSize: _M.emojiIconSize,
              color: color ?? IsmChatConfig.chatTheme.primaryColor,
              semanticLabel: 'Emoji',
              icon: icon,
            );
          }
          return IconButton(
            color: color ?? IsmChatConfig.chatTheme.primaryColor,
            icon: icon,
            onPressed: onPressed,
          );
        },
      );
}

class _MicOrSendButton extends StatelessWidget {
  const _MicOrSendButton();
  @override
  Widget build(BuildContext context) => GetX<IsmChatPageController>(
        tag: IsmChat.i.chatPageTag,
        builder: (controller) {
          final background = IsmChatConfig
                  .chatTheme.chatPageTheme?.sendButtonTheme?.backgroundColor ??
              IsmChatConfig.chatTheme.primaryColor;
          final iconColor = IsmChatConfig
                  .chatTheme.chatPageTheme?.sendButtonTheme?.iconColor ??
              IsmChatColors.whiteColor;
          final icon = AnimatedSwitcher(
            duration: IsmChatConfig.animationDuration,
            transitionBuilder: (child, animation) => ScaleTransition(
              scale: animation,
              child: child,
            ),
            // Keyed so mic <-> send animates when typing starts/stops.
            child: controller.showSendButton ||
                    !IsmChatProperties.chatPageProperties.features
                        .contains(IsmChatFeature.audioMessage)
                ? KeyedSubtree(
                    key: const ValueKey('ism-send-icon'),
                    child: _icons.sendIcon,
                  )
                : KeyedSubtree(
                    key: const ValueKey('ism-mic-icon'),
                    child: _icons.micIcon,
                  ),
          );
          if (!IsmChatResponsive.isWeb(context)) {
            // WhatsApp: 32 circle, centred in the 44 row.
            return IsmChatComposerRoundButton(
              onTap: () => unawaited(_onPressed(context, controller)),
              backgroundColor: background,
              iconColor: iconColor,
              semanticLabel:
                  controller.showSendButton ? 'Send' : 'Voice message',
              child: icon,
            );
          }
          return Container(
            decoration:
                BoxDecoration(shape: BoxShape.circle, color: background),
            child: IconButton(
              color: iconColor,
              onPressed: () => _onPressed(context, controller),
              icon: icon,
            ),
          );
        },
      );

  Future<void> _onPressed(
    BuildContext context,
    IsmChatPageController controller,
  ) async {
    if (!(controller.conversation?.isChattingAllowed == true) ||
        controller.conversation?.isBlockedByMe == true) {
      controller.showDialogCheckBlockUnBlock();
      return;
    }
    if (controller.showSendButton) {
      if (controller.isEnableRecordingAudio) {
        var audioPath = '';
        try {
          audioPath = await controller.recordVoice.stop() ?? '';
        } catch (e, st) {
          IsmChatLog.error('Stopping voice recording failed: $e', st);
        }
        controller
          ..forRecordTimer?.cancel()
          ..showSendButton = false
          ..isEnableRecordingAudio = false;
        // Nothing was recorded (start failed, mic taken by a call):
        // reading File('') below used to throw.
        if (audioPath.isEmpty) return;
        String? sizeMedia;
        WebMediaModel? webMediaModel;
        final audioAllowed = await IsmChatProperties
            .chatPageProperties.messageAllowedConfig
            .shouldAllowOutboundSend(
          context: IsmChatConfig.kNavigatorKey.currentContext ??
              IsmChatConfig.context,
          conversation: controller.conversation,
          customType: IsmChatCustomMessageType.audio,
          messageText: controller.chatInputController.text.trim(),
        );
        if (audioAllowed) {
          if (kIsWeb) {
            var bytes =
                await IsmChatUtility.fetchBytesFromBlobUrl(audioPath);

            sizeMedia = await IsmChatUtility.bytesToSize(bytes);
            webMediaModel = WebMediaModel(
              platformFile: IsmchPlatformFile(
                name: '${DateTime.now().millisecondsSinceEpoch}.mp3',
                size: bytes.length,
                bytes: bytes,
                path: audioPath,
                extension: 'mp3',
              ),
              isVideo: false,
              dataSize: sizeMedia,
              duration: Duration(
                seconds: controller.seconds,
              ),
            );
          } else {
            sizeMedia =
                await IsmChatUtility.fileToSize(File(audioPath));
          }

          final audioFileBytes = kIsWeb
              ? (webMediaModel?.platformFile.size ?? 0)
              : await File(audioPath).length();
          final sizeAllowed = await IsmChatStorageQuotaGuard
              .ensureAttachmentSizeAllowed(
            fileBytes: audioFileBytes,
          );
          if (sizeAllowed) {
            controller
              ..sendAudio(
                webMediaModel: webMediaModel,
                path: audioPath,
                conversationId:
                    controller.conversation?.conversationId ?? '',
                userId: controller
                        .conversation?.opponentDetails?.userId ??
                    '',
                duration: Duration(seconds: controller.seconds),
              )
              ..seconds = 0;
          }
        }
      } else {
        await controller.trySendTextFromComposer();
      }
    } else if (IsmChatProperties.chatPageProperties.features
        .contains(IsmChatFeature.audioMessage)) {
      if (controller.showEmojiBoard) {
        // Recording replaces the field: don't raise the keyboard.
        controller.toggleEmojiBoard(false, false);
      }
      if (controller.showAttachmentBoard) {
        controller.toggleAttachmentBoard(false, false);
      }
      if (!(await IsmChatProperties
              .chatPageProperties.isSendMediaAllowed
              ?.call(context, controller.conversation) ??
          true)) {
        return;
      }
      var allowPermission = false;
      if (kIsWeb) {
        final state = await IsmChatBlob.checkPermission('microphone');
        if (state == 'prompt') {
          // SDK dialog helper, not Get.dialog: that needs a
          // GetMaterialApp and threw in hosts using MaterialApp.
          unawaited(IsmChatContextWidget.showDialogContext(
            content: IsmChatAlertDialogBox(
              title: IsmChatStrings.micePermission,
              body: IsmChatStrings.micePermissionBody,
              tone: IsmChatDialogTone.warning,
              icon: Icons.mic_none_rounded,
              cancelLabel: IsmChatStrings.okay,
            ),
          ));
          await controller.recordVoice.hasPermission();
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
        } else {
          allowPermission = true;
        }
      } else {
        if (await controller.recordVoice.hasPermission()) {
          allowPermission = true;
        }
      }
      if (allowPermission) {
        if (!(controller
                    .conversation?.lastMessageDetails?.customType ==
                IsmChatCustomMessageType.removeMember &&
            controller.conversation?.lastMessageDetails?.userId ==
                IsmChatConfig
                    .communicationConfig.userConfig.userId)) {
          String? audioPath;
          if (!kIsWeb) {
            final dir = await getApplicationDocumentsDirectory();
            audioPath = p.join(
              dir.path,
              'audio_${DateTime.now().millisecondsSinceEpoch}.m4a',
            );
          } else {
            audioPath =
                'audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
          }

          // Enter recording mode only once the recorder really
          // started: `start` throws when the mic is busy (a call,
          // another app), and the UI used to be stuck recording.
          try {
            if (!kIsWeb) {
              const encoder = AudioEncoder.aacLc;
              if (!await controller.isEncoderSupported(encoder)) {
                return;
              }

              const config =
                  RecordConfig(encoder: encoder, numChannels: 1);
              await controller.recordVoice.start(
                config,
                path: audioPath,
              );
            } else {
              await controller.recordVoice.start(
                const RecordConfig(encoder: AudioEncoder.wav),
                path: audioPath,
              );
            }
          } catch (e, st) {
            IsmChatLog.error('Starting voice recording failed: $e', st);
            return;
          }
          controller
            ..isEnableRecordingAudio = true
            ..showSendButton = true
            ..forRecordTimer?.cancel()
            ..forRecordTimer =
                Timer.periodic(const Duration(seconds: 1), (_) {
              controller.seconds++;
            });
        }
      }
    }
  }
}

class _AttachmentIconForWeb extends StatefulWidget {
  const _AttachmentIconForWeb(this.backgroundColor);

  final Color? backgroundColor;

  @override
  State<_AttachmentIconForWeb> createState() => _AttachmentIconForWebState();
}

class _AttachmentIconForWebState extends State<_AttachmentIconForWeb>
    with TickerProviderStateMixin {
  final controller = IsmChatUtility.chatPageController;
  final layerLink = LayerLink();

  late Animation<double> curve;
  late Animation<double> _buttonAnimation;
  int? toolTipIndex;

  /// Owned here: its ticker comes from this state, so it is disposed with
  /// it. The page controller only borrows it.
  late final AnimationController _fabController;

  /// The overlay entry this button inserted, if it is still showing.
  OverlayEntry? _ownOverlayEntry;

  @override
  void initState() {
    toolTipIndex = null;
    _fabController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 100),
    )..addListener(_rebuildOverlay);
    controller.fabAnimationController = _fabController;
    curve = CurvedAnimation(
      parent: _fabController,
      curve: Curves.easeInOut,
    );

    _buttonAnimation = Tween<double>(
      begin: 10,
      end: 0,
    ).animate(curve);
    super.initState();
  }

  @override
  void dispose() {
    _fabController.removeListener(_rebuildOverlay);
    // An overlay left inserted would outlive this button on screen.
    if (_ownOverlayEntry != null &&
        identical(controller.attchmentOverlayEntry, _ownOverlayEntry)) {
      controller.removeAttachmentOverlay();
    }
    _ownOverlayEntry = null;
    if (identical(controller.fabAnimationController, _fabController)) {
      controller.fabAnimationController = null;
    }
    _fabController.dispose();
    super.dispose();
  }

  /// Rebuilds only this button's overlay entry. Calling setState on the
  /// whole Overlay rebuilt every entry (the routes too) on each animation
  /// tick, and a listener was added on every open.
  void _rebuildOverlay() {
    final entry = _ownOverlayEntry;
    if (entry != null && identical(controller.attchmentOverlayEntry, entry)) {
      entry.markNeedsBuild();
    }
  }

  void _toggle(BuildContext context) async {
    controller.textEditingController.clear();
    if (controller.showAttachment) {
      showOverLay(context);
    } else {
      await _fabController.reverse();
      if (!mounted) return;
      if (_fabController.isDismissed) {
        controller.removeAttachmentOverlay();
        _ownOverlayEntry = null;
      }
    }
  }

  void showOverLay(BuildContext context) async {
    final renderBox = context.findRenderObject() as RenderBox?;
    final size = renderBox!.size;
    final overlayState = Overlay.of(context);
    // Never stack a second entry over one that is still showing.
    controller.removeAttachmentOverlay();
    final entry = _ownOverlayEntry = OverlayEntry(
      builder: (context) => Positioned(
        bottom: size.height + IsmChatDimens.twenty,
        child: CompositedTransformFollower(
          offset: Offset(-IsmChatDimens.one,
              -(IsmChatDimens.oneHundredFifty + IsmChatDimens.thirty)),
          showWhenUnlinked: false,
          link: layerLink,
          child: Material(
            color: Colors.transparent,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: List.generate(
                IsmChatProperties.chatPageProperties.attachments.length * 2 - 1,
                (i) {
                  if (i % 2 != 0) {
                    return IsmChatDimens.boxHeight10;
                  }
                  var index = i ~/ 2;
                  var data =
                      IsmChatProperties.chatPageProperties.attachments[index];
                  return Transform(
                    transform: Matrix4.translationValues(
                      0.0,
                      _buttonAnimation.value * (index + 1),
                      0.0,
                    ),
                    child: SizedBox(
                      width: IsmChatDimens.oneHundredFifty,
                      child: InkWell(
                        hoverColor: Colors.transparent,
                        onHover: (value) {
                          if (value) {
                            toolTipIndex = index;
                          } else {
                            toolTipIndex = null;
                          }
                          _rebuildOverlay();
                        },
                        onTap: () {
                          controller.showAttachment =
                              !controller.showAttachment;
                          _toggle(context);
                          controller.onBottomAttachmentTapped(data);
                        },
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: IsmChatDimens.edgeInsets10,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: IsmChatConfig.chatTheme.primaryColor,
                              ),
                              child: Icon(
                                data.iconData,
                                color: IsmChatColors.whiteColor,
                              ),
                            ),
                            // CircleAvatar(
                            //   radius: IsmChatDimens.twenty + IsmChatDimens.two,
                            //   backgroundColor:
                            //       IsmChatConfig.chatTheme.primaryColor,
                            //   child: Icon(
                            //     data.iconData,
                            //     color: IsmChatColors.whiteColor,
                            //   ),
                            // ),
                            if (toolTipIndex == index) ...[
                              IsmChatDimens.boxWidth4,
                              Container(
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  border: Border.all(
                                      color: IsmChatColors.blackColor),
                                  borderRadius:
                                      BorderRadius.circular(IsmChatDimens.ten),
                                  color: IsmChatColors.whiteColor,
                                ),
                                width: IsmChatDimens.ninty,
                                height: IsmChatDimens.thirty,
                                child: Text(
                                  data.name.capitalizeFirst.toString(),
                                  style: IsmChatStyles.w400Black14,
                                ),
                              )
                            ]
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );

    controller.attchmentOverlayEntry = entry;
    overlayState.insert(entry);
    await _fabController.forward();
  }

  @override
  Widget build(BuildContext context) => GetX<IsmChatPageController>(
        tag: IsmChat.i.chatPageTag,
        builder: (controller) => CompositedTransformTarget(
          link: layerLink,
          child: IconButton(
            color: IsmChatColors.whiteColor,
            icon: AnimatedSwitcher(
              duration: IsmChatConfig.animationDuration,
              transitionBuilder: (child, animation) => ScaleTransition(
                scale: animation,
                child: child,
              ),
              child: controller.showAttachment
                  ? const Icon(
                      Icons.close_rounded,
                      key: ValueKey('ism-web-attach-close-icon'),
                    )
                  : KeyedSubtree(
                      key: const ValueKey('ism-web-attach-icon'),
                      child: _icons.attachment ??
                          const Icon(Icons.attachment_rounded),
                    ),
            ),
            onPressed: () {
              if (!(controller.conversation?.isChattingAllowed == true)) {
                controller.showDialogCheckBlockUnBlock();
              } else {
                controller.showAttachment = !controller.showAttachment;
                _toggle(context);
              }
            },
          ),
        ),
      );
}

/// Mobile attachment button, left of the field. Opens the inline attachment
/// panel; while it is open the icon becomes a keyboard that brings the
/// keyboard back.
class _AttachmentIcon extends GetView<IsmChatPageController> {
  const _AttachmentIcon(this.color);

  final Color? color;

  @override
  String? get tag => IsmChat.i.chatPageTag;

  @override
  Widget build(BuildContext context) => Obx(
        () => IsmChatComposerIconButton(
          key: const Key('ism-attach-button'),
          onTap: () => controller.onAttachmentButtonPressed(context),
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
            child: controller.showAttachmentBoard
                ? KeyedSubtree(
                    key: const ValueKey('ism-attach-keyboard-icon'),
                    child: _icons.keyboardIcon,
                  )
                : KeyedSubtree(
                    key: const ValueKey('ism-attach-clip-icon'),
                    child: _icons.attachmentIcon,
                  ),
          ),
        ),
      );
}

/// Mobile camera shortcut between the field and the mic. The composer hides
/// it while the field has text.
class _CameraButton extends GetView<IsmChatPageController> {
  const _CameraButton(this.color);

  final Color? color;

  @override
  String? get tag => IsmChat.i.chatPageTag;

  @override
  Widget build(BuildContext context) => IsmChatComposerIconButton(
        key: const Key('ism-camera-button'),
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
