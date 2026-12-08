import 'package:flutter/material.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// Theme for the attachment picker: the inline keyboard-height panel
/// ([IsmChatAttachmentBoard]), its optional photo gallery
/// ([AttachmentConfig.showInlineGallery]) and the bottom sheet
/// ([IsmChatAttachmentCard]).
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
    this.tileBorderRadius,
    this.handleColor,
    this.scrimColor,
    this.galleryBackgroundColor,
    this.headerTextStyle,
    this.headerIconColor,
    this.segmentBackgroundColor,
    this.segmentThumbColor,
    this.segmentTextStyle,
    this.secondaryTextStyle,
    this.selectionColor,
    this.selectionTextStyle,
    this.thumbnailPlaceholderColor,
    this.durationTextStyle,
    this.bottomBarColor,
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
        tileBorderRadius: 18,
        handleColor: IsmChatColors.attachmentHandleLight,
        scrimColor: IsmChatColors.attachmentScrim,
        galleryBackgroundColor: IsmChatColors.attachmentGalleryLight,
        headerTextStyle: IsmChatStyles.w500Black16,
        headerIconColor: IsmChatColors.blackColor,
        segmentBackgroundColor: IsmChatColors.attachmentSegmentLight,
        segmentThumbColor: IsmChatColors.attachmentSegmentThumbLight,
        segmentTextStyle: IsmChatStyles.w500Black14,
        secondaryTextStyle: IsmChatStyles.w400Black14.copyWith(
          color: IsmChatColors.attachmentSecondaryTextLight,
        ),
        selectionColor: IsmChatColors.attachmentSelection,
        selectionTextStyle: IsmChatStyles.w700White12,
        thumbnailPlaceholderColor: IsmChatColors.attachmentThumbPlaceholderLight,
        durationTextStyle: IsmChatStyles.w700White12,
        bottomBarColor: IsmChatColors.attachmentGalleryLight,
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
        tileBorderRadius: 18,
        handleColor: IsmChatColors.attachmentHandleDark,
        scrimColor: IsmChatColors.attachmentScrim,
        galleryBackgroundColor: IsmChatColors.attachmentGalleryDark,
        headerTextStyle: IsmChatStyles.w500White16,
        headerIconColor: IsmChatColors.whiteColor,
        segmentBackgroundColor: IsmChatColors.attachmentSegmentDark,
        segmentThumbColor: IsmChatColors.attachmentSegmentThumbDark,
        segmentTextStyle: IsmChatStyles.w500White14,
        secondaryTextStyle: IsmChatStyles.w400White14.copyWith(
          color: IsmChatColors.attachmentSecondaryTextDark,
        ),
        selectionColor: IsmChatColors.attachmentSelection,
        selectionTextStyle: IsmChatStyles.w700White12,
        thumbnailPlaceholderColor: IsmChatColors.attachmentThumbPlaceholderDark,
        durationTextStyle: IsmChatStyles.w700White12,
        bottomBarColor: IsmChatColors.attachmentGalleryDark,
      );

  /// Panel / sheet background.
  final Color backgroundColor;

  /// Tile label below each icon.
  final TextStyle labelTextStyle;

  /// Pill behind each attachment icon.
  final Color? tileColor;

  /// Hairline along the panel's rounded top edge.
  final Color? borderColor;

  /// Icon color per attachment type. Types missing here use
  /// [IsmChatBottomSheetAttachmentModel.backgroundColor].
  final Map<IsmChatAttachmentType, Color>? iconColors;

  /// Corner radius of the tile pill.
  final double? tileBorderRadius;

  /// Grab handle at the top of the panel and of the expanded gallery.
  final Color? handleColor;

  /// Dims the chat behind the expanded gallery (at full opacity when fully
  /// open).
  final Color? scrimColor;

  /// Background of the gallery sheet (strip and expanded gallery).
  final Color? galleryBackgroundColor;

  /// Gallery header title (album name) and album names in the Albums list.
  final TextStyle? headerTextStyle;

  /// Close / back / send icons in the gallery.
  final Color? headerIconColor;

  /// Track of the Photos | Albums switch.
  final Color? segmentBackgroundColor;

  /// Selected segment of the Photos | Albums switch.
  final Color? segmentThumbColor;

  /// Labels of the Photos | Albums switch.
  final TextStyle? segmentTextStyle;

  /// Album item counts, "N selected" and empty / limited-access notes.
  final TextStyle? secondaryTextStyle;

  /// Selection badge and send button fill.
  final Color? selectionColor;

  /// Number inside the selection badge.
  final TextStyle? selectionTextStyle;

  /// Thumbnail cell while it loads.
  final Color? thumbnailPlaceholderColor;

  /// Video duration on thumbnails.
  final TextStyle? durationTextStyle;

  /// Bar with the selection count and send button.
  final Color? bottomBarColor;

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
        tileBorderRadius: tileBorderRadius ?? fallback.tileBorderRadius,
        handleColor: handleColor ?? fallback.handleColor,
        scrimColor: scrimColor ?? fallback.scrimColor,
        galleryBackgroundColor:
            galleryBackgroundColor ?? fallback.galleryBackgroundColor,
        headerTextStyle: headerTextStyle ?? fallback.headerTextStyle,
        headerIconColor: headerIconColor ?? fallback.headerIconColor,
        segmentBackgroundColor:
            segmentBackgroundColor ?? fallback.segmentBackgroundColor,
        segmentThumbColor: segmentThumbColor ?? fallback.segmentThumbColor,
        segmentTextStyle: segmentTextStyle ?? fallback.segmentTextStyle,
        secondaryTextStyle: secondaryTextStyle ?? fallback.secondaryTextStyle,
        selectionColor: selectionColor ?? fallback.selectionColor,
        selectionTextStyle: selectionTextStyle ?? fallback.selectionTextStyle,
        thumbnailPlaceholderColor:
            thumbnailPlaceholderColor ?? fallback.thumbnailPlaceholderColor,
        durationTextStyle: durationTextStyle ?? fallback.durationTextStyle,
        bottomBarColor: bottomBarColor ?? fallback.bottomBarColor,
      );
}
