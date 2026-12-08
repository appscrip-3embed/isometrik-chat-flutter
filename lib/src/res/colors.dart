import 'package:flutter/material.dart';

class IsmChatColors {
  const IsmChatColors._();

  static const Color primaryColorLight = Color(0xFF8F3CF0);

  static const Color transparent = Colors.transparent;

  static const Color pureBlue = Colors.blue;

  static const Color backgroundColorLight = Color(0xFFF4EFFB);

  static const Color yellowColor = Color(0xFFFFB638);

  static const Color blueColor = Color(0xFF80C3E5);

  static const Color greenColor = Color(0xFF4CBB17);

  static const Color whiteColor = Color(0xFFFBFBFB);

  static const Color blackColor = Color(0xFF262428);

  static const Color redColor = Color(0xFFF30606);

  static const Color textColor = Color(0xFF3D3A41);

  static const Color greyColor = Color(0xFF5C5760);

  static const Color primaryColorDark = Color(0xFFC2A1F7);

  static const Color backgroundColorDark = Color(0xFF292929);

  static const Color greyColorLight = Color(0xFFA8A8CE);

  static const Color blueGreyColor = Color(0xFFF5F6FA);

  static const Color darkBlueGreyColor = Color(0xFFEFF0FC);

  static const Color pink = Color(0xFFFF4550);
  static Color pink100 = pink.applyIsmOpacity(.1);
  static Color pink300 = pink.applyIsmOpacity(.3);
  static Color pink400 = pink.applyIsmOpacity(.4);

  // Attachment panel defaults ([IsmChatAttachmentCardTheme.light] / dark).
  static const Color attachmentPanelLight = Color(0xFFE4E6EB);
  static const Color attachmentPanelDark = Color(0xFF1C1F22);
  static const Color attachmentTileLight = Color(0xFFFFFFFF);
  static const Color attachmentTileDark = Color(0xFF2B3035);
  static const Color attachmentBorderLight = Color(0xFFD1D4DA);
  static const Color attachmentBorderDark = Color(0xFF2E3237);
  static const Color attachmentPhotos = Color(0xFF3B82F6);
  static const Color attachmentCamera = Color(0xFF3F464D);
  static const Color attachmentCameraDark = Color(0xFFD1D5DB);
  static const Color attachmentLocation = Color(0xFF5DCB9A);
  static const Color attachmentContact = Color(0xFF6B7280);
  static const Color attachmentContactDark = Color(0xFF9CA3AF);
  static const Color attachmentDocument = Color(0xFF4A9BE0);
  // Inline attachment gallery ([AttachmentConfig.showInlineGallery]).
  static const Color attachmentHandleLight = Color(0xFFC4C7CC);
  static const Color attachmentHandleDark = Color(0xFF4A5056);
  static const Color attachmentScrim = Color(0x66000000);
  static const Color attachmentSelection = Color(0xFF25D366);
  static const Color attachmentGalleryLight = Color(0xFFFFFFFF);
  static const Color attachmentGalleryDark = Color(0xFF121416);
  static const Color attachmentThumbPlaceholderLight = Color(0xFFE9EBEE);
  static const Color attachmentThumbPlaceholderDark = Color(0xFF24282C);
  static const Color attachmentSegmentLight = Color(0xFFEDEEF0);
  static const Color attachmentSegmentDark = Color(0xFF24282C);
  static const Color attachmentSegmentThumbLight = Color(0xFFD9DBDF);
  static const Color attachmentSegmentThumbDark = Color(0xFF3A4046);
  static const Color attachmentSecondaryTextLight = Color(0xFF6B7280);
  static const Color attachmentSecondaryTextDark = Color(0xFF9CA3AF);
}

extension ColorExt on Color {
  Color applyIsmOpacity(double opacity) => withValues(alpha: opacity);
}
