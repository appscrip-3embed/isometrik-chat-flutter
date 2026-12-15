import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/utilities/blob_io.dart'
    if (dart.library.html) 'package:isometrik_chat_flutter/src/utilities/blob_html.dart';
import 'package:video_compress/video_compress.dart';

/// show the Video editing view page
class IsmChatVideoView extends StatefulWidget {
  const IsmChatVideoView({
    super.key,
    required this.file,
  });

  final XFile file;

  @override
  State<IsmChatVideoView> createState() => _IsmChatVideoViewState();
}

class _IsmChatVideoViewState extends State<IsmChatVideoView> {
  final controller = IsmChatUtility.chatPageController;

  /// Caption field; highlights picked `@mentions` in groups.
  late final TextEditingController textEditingController =
      IsmChatMentionTextEditingController(
    membersProvider: () => controller.mentionableMembers,
  );

  WebMediaModel? webMediaModel;
  bool isLoading = true;
  bool hasError = false;

  @override
  void initState() {
    super.initState();
    _startInit();
  }

  @override
  void dispose() {
    controller.hideCaptionMentions();
    textEditingController.dispose();
    super.dispose();
  }

  void _voidConfig(XFile file) async {
    try {
      setState(() {
        isLoading = true;
        hasError = false;
      });

      var name = '';
      if (kIsWeb) {
        name = '${DateTime.now().millisecondsSinceEpoch}.png';
      } else {
        name = file.path.split('/').last;
      }
      var bytes = await file.readAsBytes();
      final extension = name.split('.').last;
      var dataSize = IsmChatUtility.formatBytes(bytes.length);
      var platformFile = IsmchPlatformFile(
        name: name,
        size: bytes.length,
        bytes: bytes,
        path: file.path,
        extension: extension,
      );

      var thumbnailBytes = Uint8List(0);
      if (kIsWeb) {
        thumbnailBytes =
            await IsmChatBlob.getVideoThumbnailBytesWithPackage(bytes) ??
                Uint8List(0);
      } else {
        thumbnailBytes = await VideoCompress.getByteThumbnail(file.path,
                quality: 50, position: 1) ??
            Uint8List(0);
      }

      platformFile.thumbnailBytes = thumbnailBytes;
      webMediaModel = WebMediaModel(
        dataSize: dataSize,
        isVideo: true,
        platformFile: platformFile,
      );

      if (!mounted) return;
      setState(() {
        isLoading = false;
        hasError = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        isLoading = false;
        hasError = true;
      });
    }
  }

  void _startInit() async {
    final file = widget.file;
    _voidConfig(file);
  }

  void safeUpdate() async {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: IsmChatColors.transparent,
        appBar: AppBar(
          centerTitle: true,
          title: Text(
            webMediaModel?.dataSize ?? '',
            style: IsmChatStyles.w600White16,
          ),
          leading: const IconButton(
            onPressed: IsmChatRoute.goBack,
            icon: Icon(
              Icons.arrow_back_rounded,
              color: IsmChatColors.whiteColor,
            ),
          ),
          backgroundColor: IsmChatConfig.chatTheme.primaryColor,
          actions: [
            if (!kIsWeb) ...[
              IconButton(
                onPressed: () async {
                  var mediaFile =
                      await IsmChatRoute.goToRoute<XFile>(IsmVideoTrimmerView(
                    index: 0,
                    file: XFile(
                      webMediaModel?.platformFile.path ?? '',
                    ),
                    maxVideoTrim: 30,
                  ));
                  if (mediaFile != null) {
                    _voidConfig(mediaFile);
                    safeUpdate();
                  }
                },
                icon: const Icon(
                  Icons.content_cut_rounded,
                  color: IsmChatColors.whiteColor,
                ),
              )
            ]
          ],
        ),
        body: SafeArea(
            child: Stack(
          fit: StackFit.expand,
          children: [
            if (isLoading)
              const Center(
                child: CircularProgressIndicator(
                  color: IsmChatColors.whiteColor,
                ),
              )
            else if (hasError)
              Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.error_outline,
                      color: IsmChatColors.whiteColor,
                      size: 50,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Failed to load video',
                      style: IsmChatStyles.w600White16,
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: () {
                        _startInit();
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: IsmChatConfig.chatTheme.primaryColor,
                      ),
                      child: const Text(
                        'Retry',
                        style: TextStyle(color: IsmChatColors.whiteColor),
                      ),
                    ),
                  ],
                ),
              )
            else
              VideoViewPage(path: webMediaModel?.platformFile.path ?? ''),
          ],
        )),
        floatingActionButton: Padding(
          padding: IsmChatDimens.edgeInsetsBottom50
              .copyWith(left: IsmChatDimens.thirty),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IsmChatCaptionMentionList(
                      field: textEditingController,
                      onCaptionChanged: (value) {
                        webMediaModel?.caption = value;
                        safeUpdate();
                      },
                    ),
                    IsmChatInputField(
                      fillColor: Colors.white.withValues(alpha: .12),
                      borderRadius: 22,
                      autofocus: false,
                      padding: IsmChatDimens.edgeInsets0,
                      hint: IsmChatStrings.addCaption,
                      hintStyle: IsmChatStyles.w400White16,
                      cursorColor: IsmChatColors.whiteColor,
                      style: IsmChatStyles.w400White16,
                      controller: textEditingController,
                      // Grow up to 5 lines, then scroll inside the field
                      // so long captions don't cover the media.
                      minLines: 1,
                      maxLines: 5,
                      textInputAction: TextInputAction.newline,
                      onChanged: (value) {
                        webMediaModel?.caption = value;
                        controller.refreshCaptionMentions(value);
                        safeUpdate();
                      },
                    ),
                  ],
                ),
              ),
              IsmChatDimens.boxWidth8,
              FloatingActionButton(
                backgroundColor: IsmChatConfig.chatTheme.primaryColor,
                onPressed: () async {
                  controller.hideCaptionMentions();
                  final fileBytes = webMediaModel?.platformFile.size ?? 0;
                  final sizeAllowed = await IsmChatStorageQuotaGuard
                      .ensureAttachmentSizeAllowed(fileBytes: fileBytes);
                  if (sizeAllowed) {
                    // Paid media: delegate when user taps send
                    Map<String, dynamic>? paidMediaMetaData;
                    if (IsmChatProperties
                            .chatPageProperties.enablePaidMediaHandling &&
                        IsmChat.i.onPaidMediaSend != null) {
                      final ctx = IsmChatConfig.kNavigatorKey.currentContext ??
                          IsmChatConfig.context;
                      final result = await IsmChat.i.onPaidMediaSend!(
                        ctx,
                        controller.conversation,
                        [webMediaModel!],
                      );
                      if (result.handled) {
                        IsmChatRoute.goBack();
                        IsmChatRoute.goBack();
                        controller.webMedia.clear();
                        return;
                      }
                      paidMediaMetaData = result.metaData;
                    }
                    IsmChatRoute.goBack();
                    IsmChatRoute.goBack();
                    final allowed = await IsmChatProperties
                        .chatPageProperties.messageAllowedConfig
                        .shouldAllowOutboundSend(
                      context: IsmChatConfig.kNavigatorKey.currentContext ??
                          IsmChatConfig.context,
                      conversation: controller.conversation,
                      customType: IsmChatCustomMessageType.video,
                      messageText: controller.chatInputController.text.trim(),
                    );
                    if (allowed) {
                      await controller.sendVideo(
                        webMediaModel: webMediaModel!,
                        conversationId:
                            controller.conversation?.conversationId ?? '',
                        userId:
                            controller.conversation?.opponentDetails?.userId ??
                                '',
                        metaDataFromDelegate: paidMediaMetaData,
                      );
                    }
                  }
                },
                child: Icon(
                  Icons.send,
                  color: IsmChatConfig.chatTheme.chatPageTheme?.sendButtonTheme
                          ?.iconColor ??
                      IsmChatColors.whiteColor,
                ),
              ),
            ],
          ),
        ),
      );
}
