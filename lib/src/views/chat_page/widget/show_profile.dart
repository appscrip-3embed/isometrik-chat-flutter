import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:photo_view/photo_view.dart';

class IsmChatProfilePicView extends StatelessWidget {
  const IsmChatProfilePicView({super.key, this.userName, this.imageUrl});

  final String? userName;
  final String? imageUrl;

  @override
  Widget build(BuildContext context) {
    // Display-only: Flutter [Text] does not interpret HTML/JS (no web XSS).
    final name = (userName ?? '').trim();
    final url = (imageUrl ?? '').trim();
    // Only real http(s) URLs go to the viewer; same cache-backed provider as
    // chat images ([IsmChatMediaImageProvider]).
    final provider = url.isNotEmpty && url.isValidUrl
        ? IsmChatMediaImageProvider.fromUrl(url)
        : null;
    final tokens = IsmChatDesignTokens.of(context);

    return Scaffold(
      backgroundColor: IsmChatDesignTokens.viewerBackground,
      appBar: AppBar(
        leading: IconButton(
          onPressed: IsmChatRoute.goBack,
          icon: Icon(
            IsmChatResponsive.isWeb(context)
                ? Icons.close_rounded
                : Icons.arrow_back_rounded,
            color: IsmChatDesignTokens.viewerForeground,
          ),
        ),
        systemOverlayStyle: const SystemUiOverlayStyle(
          statusBarIconBrightness: Brightness.light,
          statusBarColor: IsmChatDesignTokens.viewerBackground,
          statusBarBrightness: Brightness.dark,
        ),
        backgroundColor: IsmChatDesignTokens.viewerBackground,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(
          name,
          style: tokens.title.copyWith(
            color: IsmChatDesignTokens.viewerForeground,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: Center(
        child: provider != null
            ? PhotoView(
                imageProvider: provider,
                minScale: PhotoViewComputedScale.contained,
                backgroundDecoration: const BoxDecoration(
                  color: IsmChatDesignTokens.viewerBackground,
                ),
                loadingBuilder: (context, event) =>
                    const IsmChatLoadingDialog(),
                wantKeepAlive: true,
              )
            : IsmChatImage.profile(
                '',
                name: name.isEmpty ? 'U' : name,
                dimensions: 160,
              ),
      ),
    );
  }
}
