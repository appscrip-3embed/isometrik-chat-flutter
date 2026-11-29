import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

class IsmChatWallpaperPreview extends StatelessWidget {
  const IsmChatWallpaperPreview(
      {super.key, this.backgroundColor, this.imagePath, this.assetSrNo});

  final String? backgroundColor;
  final XFile? imagePath;
  final int? assetSrNo;

  Future<void> _setWallpaper() async {
    final pageController =
        Get.find<IsmChatPageController>(tag: IsmChat.i.chatPageTag);
    final conversationController = IsmChatUtility.conversationController;
    if (imagePath?.path.isNotEmpty == true) {
      IsmChatUtility.showLoader();
      var wallpaperImageUrl = imagePath?.path ?? '';
      if (assetSrNo == 100) {
        final file = imagePath;
        final bytes = await file?.readAsBytes() ?? Uint8List(0);
        if (bytes.isEmpty) {
          IsmChatUtility.closeLoader();
          IsmChatUtility.showToast(IsmChatStrings.errorLoadingImage);
          return;
        }
        final fileExtension =
            kIsWeb ? 'jpg' : (file?.path.split('.').last ?? 'jpg');
        wallpaperImageUrl = await conversationController.getPresignedUrl(
          fileExtension,
          bytes,
          false,
          false,
        );
        if (wallpaperImageUrl.isEmpty ||
            !wallpaperImageUrl.isSupportedChatWallpaperUrl) {
          IsmChatUtility.closeLoader();
          IsmChatUtility.showToast(IsmChatStrings.errorLoadingImage);
          return;
        }
      }
      pageController
        ..backgroundImage = assetSrNo == 100
            ? (imagePath?.path ?? wallpaperImageUrl)
            : wallpaperImageUrl
        ..backgroundColor = '';
      var assetList =
          conversationController.userDetails?.metaData?.assetList ?? [];
      var assetIndex = assetList.indexWhere(
          (e) => e.keys.contains(pageController.conversation?.conversationId));
      if (assetIndex != -1) {
        assetList[assetIndex] = {
          '${pageController.conversation?.conversationId}':
              IsmChatBackgroundModel(
            isImage: true,
            imageUrl: wallpaperImageUrl,
            srNoBackgroundAssset: assetSrNo == 100 ? 100 : assetSrNo,
          )
        };
      } else {
        assetList.add({
          '${pageController.conversation?.conversationId}':
              IsmChatBackgroundModel(
            isImage: true,
            imageUrl: wallpaperImageUrl,
            srNoBackgroundAssset: assetSrNo == 100 ? 100 : assetSrNo,
          )
        });
      }
      await conversationController.updateUserData(
        metaData: {'assetList': assetList},
      );

      IsmChatUtility.closeLoader();
    } else {
      IsmChatUtility.showLoader();
      pageController
        ..backgroundColor = backgroundColor ?? ''
        ..backgroundImage = '';
      var assetList =
          conversationController.userDetails?.metaData?.assetList ?? [];
      var assetIndex = assetList.indexWhere(
          (e) => e.keys.contains(pageController.conversation?.conversationId));

      if (assetIndex != -1) {
        assetList[assetIndex] = {
          '${pageController.conversation?.conversationId}':
              IsmChatBackgroundModel(
            color: backgroundColor,
            isImage: false,
            srNoBackgroundAssset: assetSrNo,
          )
        };
      } else {
        assetList.add({
          '${pageController.conversation?.conversationId}':
              IsmChatBackgroundModel(
            color: backgroundColor,
            isImage: false,
            srNoBackgroundAssset: assetSrNo,
          )
        });
      }
      await conversationController.updateUserData(
        metaData: {'assetList': assetList},
      );
      IsmChatUtility.closeLoader();
    }
    await conversationController.getUserData(isLoading: true);
    if (assetSrNo != 100) IsmChatRoute.goBack();
    IsmChatRoute.goBack();
  }

  ImageProvider? get _imageProvider {
    if (imagePath == null) return null;
    if (imagePath?.path.contains('blob') == true) {
      return NetworkImage(imagePath?.path ?? '');
    }
    if (imagePath?.path.contains('packages/isometrik_chat_flutter/assets') ==
        true) {
      return AssetImage(imagePath?.path ?? '');
    }
    return FileImage(File(imagePath?.path ?? ''));
  }

  @override
  Widget build(BuildContext context) {
    final tokens = IsmChatDesignTokens.of(context);
    final pageTheme = IsmChatConfig.chatTheme.chatPageTheme;
    final primary = IsmChatConfig.chatTheme.primaryColor ?? tokens.accent;
    final maxBubbleWidth =
        IsmChatDimens.percentWidth(IsmChatResponsive.isWeb(context) ? .3 : .72);
    final image = _imageProvider;
    final opponentText =
        pageTheme?.opponentMessageTheme?.textStyle ?? IsmChatStyles.w400Black14;
    final selfText =
        pageTheme?.selfMessageTheme?.textStyle ?? IsmChatStyles.w500White14;
    final readTick =
        pageTheme?.messageStatusTheme?.readCheckColor ?? Colors.blue;

    return Scaffold(
      appBar: IsmChatAppBar(
        title: Text(
          IsmChatStrings.preview,
          style: IsmChatConfig.chatTheme.chatPageHeaderTheme?.titleStyle ??
              IsmChatStyles.w600White18,
        ),
        centerTitle: false,
      ),
      body: DecoratedBox(
        decoration: BoxDecoration(
          color: backgroundColor?.isNotEmpty == true
              ? backgroundColor?.toColor
              : null,
          image: image != null
              ? DecorationImage(image: image, fit: BoxFit.cover)
              : null,
        ),
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 20, 12, 0),
                  child: Column(
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          color:
                              pageTheme?.centerMessageTheme?.backgroundColor ??
                                  IsmChatConfig.chatTheme.backgroundColor,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        child: Text(
                          IsmChatStrings.today,
                          style: pageTheme?.centerMessageTheme?.textStyle ??
                              IsmChatStyles.w500Black12
                                  .copyWith(color: primary),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: _SampleBubble(
                          maxWidth: maxBubbleWidth,
                          isMe: false,
                          color: pageTheme
                                  ?.opponentMessageTheme?.backgroundColor ??
                              IsmChatConfig.chatTheme.backgroundColor,
                          borderColor: primary,
                          text: IsmChatStrings.wallpaperSampleIncoming,
                          textStyle: opponentText,
                          time: DateFormat('hh:mm a').format(DateTime.now()),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerRight,
                        child: _SampleBubble(
                          maxWidth: maxBubbleWidth,
                          isMe: true,
                          color: pageTheme?.selfMessageTheme?.backgroundColor ??
                              primary,
                          text: IsmChatStrings.wallpaperSampleOutgoing,
                          textStyle: selfText,
                          time: DateFormat('hh:mm a').format(
                            DateTime.now().add(const Duration(minutes: 1)),
                          ),
                          tickColor: readTick,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(IsmChatDesignTokens.gutter),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: Material(
                      color: tokens.accent,
                      borderRadius: BorderRadius.circular(14),
                      clipBehavior: Clip.antiAlias,
                      elevation: 2,
                      shadowColor: Colors.black26,
                      child: InkWell(
                        onTap: _setWallpaper,
                        child: Center(
                          child: Text(
                            IsmChatStrings.setWallpaper,
                            style: tokens.button,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A chat bubble sample over the wallpaper being previewed.
class _SampleBubble extends StatelessWidget {
  const _SampleBubble({
    required this.maxWidth,
    required this.isMe,
    required this.color,
    required this.text,
    required this.textStyle,
    required this.time,
    this.borderColor,
    this.tickColor,
  });

  final double maxWidth;
  final bool isMe;
  final Color? color;
  final Color? borderColor;
  final String text;
  final TextStyle textStyle;
  final String time;
  final Color? tickColor;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
          decoration: BoxDecoration(
            color: color,
            border:
                borderColor == null ? null : Border.all(color: borderColor!),
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(isMe ? 12 : 2),
              topRight: Radius.circular(isMe ? 2 : 12),
              bottomLeft: const Radius.circular(12),
              bottomRight: const Radius.circular(12),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(text, style: textStyle),
              const SizedBox(height: 2),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    time,
                    style: textStyle.copyWith(
                      fontSize: 11,
                      color: textStyle.color?.withValues(alpha: .7),
                    ),
                  ),
                  if (tickColor != null) ...[
                    const SizedBox(width: 3),
                    Icon(Icons.done_all_rounded, size: 15, color: tickColor),
                  ],
                ],
              ),
            ],
          ),
        ),
      );
}
