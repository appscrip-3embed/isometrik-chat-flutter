import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/src/res/res.dart';
import 'package:isometrik_chat_flutter/src/utilities/image_decode_size.dart';
import 'package:isometrik_chat_flutter/src/utilities/local_bytes_cache.dart';
import 'package:isometrik_chat_flutter/src/utilities/utilities.dart';

String _buildInitials(String name, {int maxLetters = 2}) {
  final trimmed = name.trim();
  if (trimmed.isEmpty) return 'U';

  final parts = trimmed.split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
  if (parts.isEmpty) return 'U';

  final letters = <String>[];
  for (final part in parts) {
    if (part.isEmpty) continue;
    final firstRune = part.runes.isEmpty ? null : part.runes.first;
    if (firstRune == null) continue;
    letters.add(String.fromCharCode(firstRune).toUpperCase());
    if (letters.length >= maxLetters) break;
  }

  if (letters.isEmpty) return 'U';
  if (letters.length == 1) return letters.first;
  return letters.take(maxLetters).join();
}

class IsmChatImage extends StatelessWidget {
  const IsmChatImage(
    this.imageUrl, {
    this.name,
    this.dimensions,
    this.isNetworkImage = true,
    this.isBytes = false,
    super.key,
    this.radius,
    this.backgroundColor,
    this.initialsColor,
  })  : _name = name ?? 'U',
        _isProfileImage = false;

  const IsmChatImage.profile(
    this.imageUrl, {
    this.name,
    this.dimensions = 48,
    this.isNetworkImage = true,
    this.isBytes = false,
    super.key,
    this.radius,
    this.backgroundColor,
    this.initialsColor,
  })  : _name = name ?? 'U',
        _isProfileImage = true,
        assert(dimensions != null, 'Dimensions cannot be null');

  final String imageUrl;
  final String? name;
  final Color? backgroundColor;

  /// Color of the fallback initials shown when there is no profile image.
  ///
  /// Defaults to [IsmChatThemeData.primaryColor]. Set it (together with
  /// [backgroundColor]) when the avatar sits on a surface close to the
  /// primary color, where the default initials would not be visible.
  final Color? initialsColor;
  final double? dimensions;
  final bool isNetworkImage;
  final double? radius;
  final bool isBytes;
  final String _name;
  final bool _isProfileImage;

  @override
  Widget build(BuildContext context) {
    final side = _isProfileImage ? dimensions : context.width * 0.6;
    // Avatars and thumbnails are small squares; decode them at that size
    // rather than the full source image.
    final decodeWidth = side == null
        ? null
        : IsmChatImageDecodeSize.cover(context, Size.square(side));
    return SizedBox.square(
        dimension: side,
        child: ClipRRect(
          borderRadius: _isProfileImage
              ? BorderRadius.circular(dimensions! / 2)
              : BorderRadius.circular(radius ?? IsmChatDimens.eight),
          child: isNetworkImage
              ? _NetworkImage(
                  backgroundColor: backgroundColor,
                  initialsColor: initialsColor,
                  imageUrl: imageUrl,
                  isProfileImage: _isProfileImage,
                  name: _name,
                  decodeWidth: decodeWidth)
              : isBytes
                  ? _MemeroyImage(
                      backgroundColor: backgroundColor,
                      initialsColor: initialsColor,
                      imageUrl: imageUrl,
                      name: _name,
                      isProfileImage: _isProfileImage,
                      decodeWidth: decodeWidth,
                    )
                  : _FileImage(
                      backgroundColor: backgroundColor,
                      initialsColor: initialsColor,
                      imageUrl: imageUrl,
                      name: _name,
                      isProfileImage: _isProfileImage,
                      decodeWidth: decodeWidth,
                    ),
        ),
      );
  }
}

class _FileImage extends StatelessWidget {
  const _FileImage({
    required this.imageUrl,
    required this.name,
    required this.isProfileImage,
    this.backgroundColor,
    this.initialsColor,
    this.decodeWidth,
  });
  final int? decodeWidth;
  final String imageUrl;
  final String name;
  final bool isProfileImage;
  final Color? backgroundColor;
  final Color? initialsColor;

  @override
  Widget build(BuildContext context) {
    if (imageUrl.trim().isEmpty) {
      return _ErrorImage(
        backgroundColor: backgroundColor,
        initialsColor: initialsColor,
        isProfileImage: isProfileImage,
        name: name,
      );
    }
    return Image.file(
      File(imageUrl),
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      cacheWidth: decodeWidth,
      errorBuilder: (_, __, ___) => _ErrorImage(
        backgroundColor: backgroundColor,
        initialsColor: initialsColor,
        isProfileImage: isProfileImage,
        name: name,
      ),
    );
  }
}

class _MemeroyImage extends StatelessWidget {
  const _MemeroyImage({
    required this.imageUrl,
    required this.name,
    required this.isProfileImage,
    this.backgroundColor,
    this.initialsColor,
    this.decodeWidth,
  });
  final int? decodeWidth;
  final String imageUrl;
  final String name;
  final bool isProfileImage;
  final Color? backgroundColor;
  final Color? initialsColor;

  @override
  Widget build(BuildContext context) {
    Uint8List? bytes;
    if (imageUrl.isNotEmpty && imageUrl != 'null') {
      bytes = IsmChatLocalBytesCache.decode(imageUrl);
    }
    if (bytes == null || bytes.isEmpty) {
      return _ErrorImage(
        backgroundColor: backgroundColor,
        initialsColor: initialsColor,
        isProfileImage: isProfileImage,
        name: name,
      );
    }
    return Image.memory(
      bytes,
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      cacheWidth: decodeWidth,
      errorBuilder: (_, __, ___) => _ErrorImage(
        backgroundColor: backgroundColor,
        initialsColor: initialsColor,
        isProfileImage: isProfileImage,
        name: name,
      ),
    );
  }
}

class _NetworkImage extends StatelessWidget {
  const _NetworkImage({
    required this.imageUrl,
    required bool isProfileImage,
    required String name,
    this.backgroundColor,
    this.initialsColor,
    this.decodeWidth,
  })  : _isProfileImage = isProfileImage,
        _name = name;

  final int? decodeWidth;
  final String imageUrl;
  final Color? backgroundColor;
  final Color? initialsColor;
  final bool _isProfileImage;
  final String _name;

  @override
  Widget build(BuildContext context) {
    if (imageUrl.trim().isEmpty) {
      return _ErrorImage(
        backgroundColor: backgroundColor,
        initialsColor: initialsColor,
        isProfileImage: _isProfileImage,
        name: _name,
      );
    }

    return CachedNetworkImage(
        imageUrl: imageUrl,
        fit: BoxFit.cover,
        alignment: Alignment.center,
        cacheKey: imageUrl,
        memCacheWidth: decodeWidth,
        // DecorationImage in imageBuilder decodes async; failures (e.g. SVG
        // cached as a file) skip errorWidget — use Image.errorBuilder instead.
        imageBuilder: (context, imageProvider) => Image(
              image: imageProvider,
              fit: BoxFit.cover,
              width: double.infinity,
              height: double.infinity,
              errorBuilder: (_, __, ___) => _ErrorImage(
                backgroundColor: backgroundColor,
                initialsColor: initialsColor,
                isProfileImage: _isProfileImage,
                name: _name,
              ),
            ),
        placeholder: (context, url) => Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            border: Border.all(color: IsmChatColors.whiteColor),
            color: backgroundColor ??
                IsmChatConfig.chatTheme.primaryColor?.applyIsmOpacity(0.2),
            shape: _isProfileImage ? BoxShape.circle : BoxShape.rectangle,
          ),
          child: _isProfileImage
              ? _ProfileInitials(
                  name: _name,
                  style: IsmChatStyles.w600Black20.copyWith(
                    color:
                        initialsColor ?? IsmChatConfig.chatTheme.primaryColor,
                  ),
                )
              : const Center(
                  child: SizedBox(
                    width: 30,
                    height: 30,
                    child: CircularProgressIndicator.adaptive(
                      strokeWidth: 2.5,
                    ),
                  ),
                ),
        ),
        errorWidget: (context, url, error) => _ErrorImage(
            backgroundColor: backgroundColor,
            initialsColor: initialsColor,
            isProfileImage: _isProfileImage,
            name: _name),
      );
  }
}

class _ErrorImage extends StatelessWidget {
  const _ErrorImage({
    required bool isProfileImage,
    required String name,
    this.backgroundColor,
    this.initialsColor,
  })  : _isProfileImage = isProfileImage,
        _name = name;

  final bool _isProfileImage;
  final Color? backgroundColor;
  final Color? initialsColor;
  final String _name;

  @override
  Widget build(BuildContext context) => Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          border: Border.all(color: IsmChatColors.whiteColor),
          color: backgroundColor ??
              IsmChatConfig.chatTheme.primaryColor!.applyIsmOpacity(0.2),
          shape: _isProfileImage ? BoxShape.circle : BoxShape.rectangle,
        ),
        child: _isProfileImage
            ? _ProfileInitials(
                name: _name,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 20,
                  color: initialsColor ?? IsmChatConfig.chatTheme.primaryColor,
                ),
              )
            : Container(
                decoration: BoxDecoration(
                  color: IsmChatColors.greyColor.applyIsmOpacity(0.2),
                  borderRadius: BorderRadius.circular(IsmChatDimens.eight),
                ),
                alignment: Alignment.center,
                child: Text(
                  IsmChatStrings.errorLoadingImage,
                ),
              ),
      );
}

/// Initials inside a profile circle, shrunk to fit small avatars.
///
/// [style]'s font size is kept on large avatars and capped at ~45% of the
/// circle on small ones, so two letters never spill past the background.
class _ProfileInitials extends StatelessWidget {
  const _ProfileInitials({required this.name, required this.style});

  final String name;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final initials = _buildInitials(name);
          final side = constraints.biggest.shortestSide;
          if (!side.isFinite || side <= 0) {
            return Text(initials, style: style);
          }
          final fontSize = math.min(style.fontSize ?? 20, side * 0.45);
          return Padding(
            padding: EdgeInsets.all(side * 0.1),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                initials,
                maxLines: 1,
                style: style.copyWith(fontSize: fontSize),
              ),
            ),
          );
        },
      );
}
