import 'package:flutter/material.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// Theme for the attachment picker: the inline keyboard-height panel
/// ([IsmChatAttachmentBoard]) and the bottom sheet ([IsmChatAttachmentCard]).
///
/// Reuse via [IsmChatConfig.chatTheme.chatPageTheme.attachmentCardTheme].
/// Optional fields left null fall back to the SDK light/dark default for the
/// current brightness (see [IsmChatThemeResolver.attachmentCard]).
class IsmChatAttachmentCardTheme {
  const IsmChatAttachmentCardTheme({
    required this.backgroundColor,
    required this.labelTextStyle,
    this.tileColor,
    this.borderColor,
    this.iconColors,
  });

  factory IsmChatAttachmentCardTheme.light() => IsmChatAttachmentCardTheme(
        backgroundColor: IsmChatColors.attachmentPanelLight,
        labelTextStyle: IsmChatStyles.w400Black14,
        tileColor: IsmChatColors.attachmentTileLight,
        borderColor: IsmChatColors.attachmentBorderLight,
        iconColors: const {
          IsmChatAttachmentType.gallery: IsmChatColors.attachmentPhotos,
          IsmChatAttachmentType.camera: IsmChatColors.attachmentCamera,
          IsmChatAttachmentType.location: IsmChatColors.attachmentLocation,
          IsmChatAttachmentType.contact: IsmChatColors.attachmentContact,
          IsmChatAttachmentType.document: IsmChatColors.attachmentDocument,
        },
      );

  factory IsmChatAttachmentCardTheme.dark() => IsmChatAttachmentCardTheme(
        backgroundColor: IsmChatColors.attachmentPanelDark,
        labelTextStyle: IsmChatStyles.w400White14,
        tileColor: IsmChatColors.attachmentTileDark,
        borderColor: IsmChatColors.attachmentBorderDark,
        iconColors: const {
          IsmChatAttachmentType.gallery: IsmChatColors.attachmentPhotos,
          IsmChatAttachmentType.camera: IsmChatColors.attachmentCameraDark,
          IsmChatAttachmentType.location: IsmChatColors.attachmentLocation,
          IsmChatAttachmentType.contact: IsmChatColors.attachmentContactDark,
          IsmChatAttachmentType.document: IsmChatColors.attachmentDocument,
        },
      );

  /// Panel / sheet background.
  final Color backgroundColor;

  /// Tile label below each icon.
  final TextStyle labelTextStyle;

  /// Circle behind each attachment icon.
  final Color? tileColor;

  /// Hairline along the panel's rounded top edge.
  final Color? borderColor;

  /// Icon color per attachment type. Types missing here use
  /// [IsmChatBottomSheetAttachmentModel.backgroundColor].
  final Map<IsmChatAttachmentType, Color>? iconColors;

  /// Fills null optional fields from [fallback].
  IsmChatAttachmentCardTheme withDefaults(
    IsmChatAttachmentCardTheme fallback,
  ) =>
      IsmChatAttachmentCardTheme(
        backgroundColor: backgroundColor,
        labelTextStyle: labelTextStyle,
        tileColor: tileColor ?? fallback.tileColor,
        borderColor: borderColor ?? fallback.borderColor,
        iconColors: {
          ...?fallback.iconColors,
          ...?iconColors,
        },
      );
}
