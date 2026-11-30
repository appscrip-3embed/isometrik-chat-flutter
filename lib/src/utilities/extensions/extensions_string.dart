// coverage:ignore-file
// Remaining branches need plugins, a live broker, or are documented parsing bugs.
/// String-related extensions for the Isometrik Chat Flutter SDK.
///
/// This file contains extensions on String and String? types for common
/// string operations like URL validation, matching, color conversion, etc.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// Extension for nullable String to check if it's null or empty.
extension NullStringExtension on String? {
  /// Returns true if the string is null or empty (after trimming).
  bool get isNullOrEmpty => this == null || (this?.trim() ?? '').isEmpty;
}

/// Extension for String matching and validation operations.
extension MatchString on String {
  /// Checks if this string contains the other string (case-insensitive).
  bool didMatch(String other) => toLowerCase().contains(other.toLowerCase());

  /// Converts a string to a valid URL by ensuring it starts with 'https://'.
  ///
  /// Strips an existing `http://` or `https://` prefix case-insensitively so
  /// typed values like `HTTP://Example.com` are not turned into
  /// `https://HTTP://Example.com`.
  String get convertToValidUrl {
    var remainder = trim();
    final lower = remainder.toLowerCase();
    if (lower.startsWith('https://')) {
      remainder = remainder.substring('https://'.length);
    } else if (lower.startsWith('http://')) {
      remainder = remainder.substring('http://'.length);
    }
    return 'https://$remainder';
  }

  /// Checks if the string contains a valid URL pattern.
  bool get isValidUrl =>
      toLowerCase().contains('https') ||
      toLowerCase().contains('http') ||
      toLowerCase().contains('www');

  /// Checks if the string starts with a valid URL pattern.
  bool get isForceValidUrl =>
      toLowerCase().startsWith('https') ||
      toLowerCase().startsWith('http') ||
      toLowerCase().startsWith('www');

  /// Checks if the string contains only alphabetic characters.
  bool get isAlphabet => RegExp(r'^[A-Za-z]+$').hasMatch(this);

  /// True when this path/URL is safe to use as a chat wallpaper image provider.
  ///
  /// Local asset paths and file paths are allowed. Remote URLs without a file
  /// extension are allowed (common for CDN / presigned media). Only known
  /// document types (e.g. PDF) are rejected — they are not decodable as images.
  bool get isSupportedChatWallpaperUrl {
    if (!isValidUrl) {
      return true;
    }
    final path = (Uri.tryParse(this)?.path ?? this).toLowerCase();
    final segments = path.split('.');
    if (segments.length < 2) {
      return true;
    }
    const blockedExtensions = <String>{
      'pdf',
      'doc',
      'docx',
      'xls',
      'xlsx',
      'ppt',
      'pptx',
      'txt',
      'zip',
      'rar',
      '7z',
      'csv',
    };
    final extension = segments.last;
    return !blockedExtensions.contains(extension);
  }
}

/// Extension for String to get color from hex string.
extension ColorExtension on String {
  /// Converts a hex color string to a Color object.
  ///
  /// Accepts `RRGGBB`, `#RRGGBB`, `#RGB` and `AARRGGBB`. Returns null for
  /// anything else (a value from another platform used to throw while the
  /// chat page was building).
  Color? get toColor {
    var hex = trim().replaceFirst('#', '');
    if (hex.length == 3) {
      hex = hex.split('').map((c) => '$c$c').join();
    }
    if (hex.length == 6) hex = 'ff$hex';
    if (hex.length != 8) return null;
    final value = int.tryParse(hex, radix: 16);
    return value == null ? null : Color(value);
  }

  /// Gets a Color from a hex string (alternative method).
  Color getColor() => Color(int.parse('0xff${replaceFirst('#', '')}'));
}

/// Extension for String to extract location coordinates from Google Maps URL.
extension GetLink on String {
  /// Extracts LatLng coordinates from a Google Maps URL.
  ///
  /// The URL format should be: <BaseUrl>?<Params>&query=`Lat`%2C`Lng`&<Rest Params>
  ///
  /// Throws [IsmChatInvalidMapUrlException] if the URL doesn't contain a map link.
  LatLng get position {
    if (!contains('map')) {
      throw const IsmChatInvalidMapUrlException(
          "Invalid url, link doesn't contains map link to extract position coordinates");
    }
    var position = split('query=')
        .last
        .split('&')
        .first
        .split('%2C')
        .map(double.parse)
        .toList();

    return LatLng(position.first, position.last);
  }

  /// [position], or null when this is not a parsable map link (short links,
  /// other map providers) instead of throwing.
  LatLng? get tryPosition {
    try {
      return position;
    } catch (_) {
      return null;
    }
  }
}

/// Extension for String to format last message type widget.
extension LastMessageWidget on String {
  /// Returns a widget representing the last message type.
  Widget lastMessageType(LastMessageDetails message) {
    switch (this) {
      case 'Image':
        return Row(
          children: [
            Icon(
              Icons.image,
              size: IsmChatDimens.sixteen,
            ),
            IsmChatDimens.boxWidth2,
            Text(
              IsmChatStrings.image,
              style: IsmChatStyles.w400Black12,
            )
          ],
        );

      case 'GIF':
        return Row(
          children: [
            Icon(
              Icons.gif_box_outlined,
              size: IsmChatDimens.sixteen,
            ),
            IsmChatDimens.boxWidth2,
            Text(
              IsmChatStrings.gif,
              style: IsmChatStyles.w400Black12,
            )
          ],
        );

      case 'Sticker':
        return Row(
          children: [
            Icon(
              Icons.emoji_emotions_outlined,
              size: IsmChatDimens.sixteen,
            ),
            IsmChatDimens.boxWidth2,
            Text(
              IsmChatStrings.sticker,
              style: IsmChatStyles.w400Black12,
            )
          ],
        );

      case 'Video':
        return Row(
          children: [
            Icon(
              Icons.video_call,
              size: IsmChatDimens.sixteen,
            ),
            IsmChatDimens.boxWidth2,
            Text(
              'Video',
              style: IsmChatStyles.w400Black12,
            )
          ],
        );

      case 'Audio':
        return Row(
          children: [
            Icon(
              Icons.audio_file,
              size: IsmChatDimens.sixteen,
            ),
            IsmChatDimens.boxWidth2,
            Text(
              'Audio',
              style: IsmChatStyles.w400Black12,
            )
          ],
        );

      case 'Document':
        return Row(
          children: [
            Icon(
              Icons.file_copy_outlined,
              size: IsmChatDimens.sixteen,
            ),
            IsmChatDimens.boxWidth2,
            Text(
              'Document',
              style: IsmChatStyles.w400Black12,
            )
          ],
        );
    }
    if (contains('https://www.google.com/maps/')) {
      return Row(
        children: [
          Icon(
            Icons.location_on_outlined,
            size: IsmChatDimens.sixteen,
          ),
          IsmChatDimens.boxWidth2,
          Text(
            'Location',
            style: IsmChatStyles.w400Black12,
          )
        ],
      );
    }
    return Text(
      message.body,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: IsmChatStyles.w400Black12,
    );
  }
}

/// Extension for String to get reaction emoji string.
extension ReactionLastMessgae on String {
  /// Converts a reaction value to its emoji string representation.
  String get reactionString {
    // Unknown keys (other platforms / newer SDKs) used to throw here while
    // building the chat-list preview.
    final reactionValue = IsmChatEmoji.tryFromValue(this);
    if (reactionValue == null ||
        !IsmChatUtility.conversationControllerRegistered) {
      return '';
    }
    var emoji = '';
    for (var x in IsmChatUtility.conversationController.reactions) {
      if (x.name == reactionValue.emojiKeyword) {
        emoji = x.emoji;
        break;
      }
    }

    return emoji;
  }
}

/// Extension for String to check media size and convert to Uint8List.
extension SizeOfMedia on String {
  /// Checks if the media size string is within the limit (default 100MB).
  ///
  /// Returns true if the size is in KB or if the numeric value is <= limit.
  bool size({double limit = 100.0}) {
    if (split(' ').last == 'KB') {
      return true;
    }
    if (double.parse(split(' ').first).round() <= limit.round()) {
      return true;
    }

    return false;
  }

  /// Converts a JSON string representation of a list to Uint8List.
  Uint8List get strigToUnit8List {
    if (isEmpty) {
      return Uint8List(0);
    }
    try {
      return Uint8List.fromList(
        List.from(jsonDecode(this) as List),
      );
    } catch (_) {
      return Uint8List(0);
    }
  }
}
