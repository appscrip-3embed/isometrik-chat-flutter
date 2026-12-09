import 'package:flutter/material.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/widgets/composer_buttons.dart';

/// Icon overrides for the message composer ([IsmChatMessageField]) and the
/// thread composer. Set on [IsmChatPageProperties.composerIcons].
///
/// Every field is optional: null keeps the SDK icon. A plain [Icon] without
/// a color picks up the theme color of its slot
/// ([IsmChatTextFiledTheme.attchmentColor], [IsmChatTextFiledTheme.cameraColor],
/// [IsmChatTextFiledTheme.emojiColor], [IsmChatSendButtonTheme.iconColor]).
/// Any other widget (an SVG, an image) works too; size it about 24.
///
/// ```dart
/// IsmChatPageProperties(
///   composerIcons: IsmChatComposerIcons(
///     attachment: const Icon(Icons.add),
///     camera: SvgPicture.asset('assets/camera.svg', width: 24),
///     emoji: const Icon(Icons.sticky_note_2_outlined),
///   ),
/// )
/// ```
class IsmChatComposerIcons {
  const IsmChatComposerIcons({
    this.attachment,
    this.camera,
    this.emoji,
    this.keyboard,
    this.mic,
    this.send,
  });

  /// Button left of the field that opens the attachment panel.
  /// SDK default: a thin plus (iOS weight).
  final Widget? attachment;

  /// Camera shortcut between the field and the mic. Hidden while the user
  /// types. Shown only when [IsmChatPageProperties.attachments] contains
  /// [IsmChatAttachmentType.camera]. SDK default: a line camera
  /// ([IsmChatComposerCameraIcon]).
  final Widget? camera;

  /// Sticker button inside the field, on the right; opens the emoji / GIF
  /// panel. Falls back to [IsmChatPageProperties.emojiIcon], then the SDK
  /// sticker ([IsmChatComposerStickerIcon]).
  final Widget? emoji;

  /// Replaces the attachment or emoji icon while its panel is open; tapping
  /// it brings the keyboard back. SDK default: [Icons.keyboard_outlined].
  final Widget? keyboard;

  /// Round button icon while the field is empty and voice notes are on
  /// ([IsmChatFeature.audioMessage]). SDK default: [Icons.mic_rounded].
  final Widget? mic;

  /// Round button icon while typing, editing or recording.
  /// SDK default: [Icons.send_rounded].
  final Widget? send;

  /// [attachment] or the SDK default.
  Widget get attachmentIcon => attachment ?? const IsmChatComposerPlusIcon();

  /// [camera] or the SDK default.
  Widget get cameraIcon => camera ?? const IsmChatComposerCameraIcon();

  /// [emoji], then [fallback] (the legacy `emojiIcon`), then the SDK default.
  Widget emojiIcon([Widget? fallback]) =>
      emoji ?? fallback ?? const IsmChatComposerStickerIcon();

  /// [keyboard] or the SDK default.
  Widget get keyboardIcon => keyboard ?? const Icon(Icons.keyboard_outlined);

  /// [mic] or the SDK default.
  Widget get micIcon => mic ?? const Icon(Icons.mic_rounded);

  /// [send] or the SDK default.
  Widget get sendIcon => send ?? const Icon(Icons.send_rounded);
}
