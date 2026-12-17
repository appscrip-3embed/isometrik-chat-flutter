import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// show the Photo and Video editing view page
class IsmChatImageEditView extends StatelessWidget {
  const IsmChatImageEditView({super.key});

  @override
  Widget build(BuildContext context) => GetX<IsmChatPageController>(
        tag: IsmChat.i.chatPageTag,
        initState: (state) {
          state.controller
            ?..textEditingController.clear()
            ..hideCaptionMentions();
        },
        builder: (controller) => Scaffold(
          backgroundColor: IsmChatColors.blackColor,
          appBar: IsmChatAppBar(
            title: Text(
              controller.webMedia.first.dataSize,
              style: IsmChatConfig.chatTheme.chatPageHeaderTheme?.titleStyle ??
                  IsmChatStyles.w600White14,
            ),
            centerTitle: true,
            action: [
              IconButton(
                onPressed: () {
                  controller.cropImage(
                    url: controller.webMedia.first.platformFile.path ?? '',
                  );
                },
                icon: Icon(
                  Icons.crop,
                  size: IsmChatDimens.twenty,
                  color:
                      IsmChatConfig.chatTheme.chatPageHeaderTheme?.iconColor ??
                          IsmChatColors.whiteColor,
                ),
              ),
              IconButton(
                onPressed: () {
                  controller.paintImage(
                    url: controller.webMedia.first.platformFile.path ?? '',
                  );
                },
                icon: Icon(
                  Icons.edit,
                  size: IsmChatDimens.twenty,
                  color:
                      IsmChatConfig.chatTheme.chatPageHeaderTheme?.iconColor ??
                          IsmChatColors.whiteColor,
                ),
              ),
            ],
            leading: IconButton(
              icon: Icon(
                Icons.clear,
                size: IsmChatDimens.twenty,
                color: IsmChatConfig.chatTheme.chatPageHeaderTheme?.iconColor ??
                    IsmChatColors.whiteColor,
              ),
              onPressed: IsmChatRoute.goBack,
            ),
          ),
          body: Image.memory(
            controller.webMedia.first.platformFile.bytes ?? Uint8List(0),
            fit: BoxFit.contain,
            height: IsmChatDimens.percentHeight(1),
            width: IsmChatDimens.percentWidth(1),
            alignment: Alignment.center,
          ),
          floatingActionButton: Padding(
            padding: IsmChatDimens.edgeInsetsLeft10
                .copyWith(left: IsmChatDimens.thirty),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IsmChatCaptionMentionList(
                        field: controller.textEditingController,
                        onCaptionChanged: (value) {
                          controller.webMedia.first.caption = value;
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
                        controller: controller.textEditingController,
                        // Grow up to 5 lines, then scroll inside the field
                        // so long captions don't cover the media.
                        minLines: 1,
                        maxLines: 5,
                        textInputAction: TextInputAction.newline,
                        onChanged: (value) {
                          controller.webMedia.first.caption = value;
                          controller.refreshCaptionMentions(value);
                        },
                      ),
                    ],
                  ),
                ),
                IsmChatDimens.boxWidth8,
                IsmChatStartChatFAB(
                  onTap: () async {
                    controller.hideCaptionMentions();
                    final fileBytes =
                        controller.webMedia.first.platformFile.size ?? 0;
                    final sizeAllowed = await IsmChatStorageQuotaGuard
                        .ensureAttachmentSizeAllowed(fileBytes: fileBytes);
                    if (sizeAllowed) {
                      // Paid media: delegate when user taps send
                      Map<String, dynamic>? paidMediaMetaData;
                      if (IsmChatProperties
                              .chatPageProperties.enablePaidMediaHandling &&
                          IsmChat.i.onPaidMediaSend != null) {
                        final ctx =
                            IsmChatConfig.kNavigatorKey.currentContext ??
                                IsmChatConfig.context;
                        final result = await IsmChat.i.onPaidMediaSend!(
                          ctx,
                          controller.conversation,
                          [controller.webMedia.first],
                        );
                        if (result.handled) {
                          IsmChatRoute.goBack();
                          controller.webMedia.clear();
                          return;
                        }
                        paidMediaMetaData = result.metaData;
                      }
                      IsmChatRoute.goBack();
                      final allowed = await IsmChatProperties
                          .chatPageProperties.messageAllowedConfig
                          .shouldAllowOutboundSend(
                        context: context,
                        conversation: controller.conversation,
                        customType: IsmChatCustomMessageType.image,
                        messageText: controller.chatInputController.text.trim(),
                      );
                      if (allowed) {
                        await controller.sendImage(
                          conversationId:
                              controller.conversation?.conversationId ?? '',
                          userId: controller
                                  .conversation?.opponentDetails?.userId ??
                              '',
                          webMediaModel: controller.webMedia.first,
                          metaDataFromDelegate: paidMediaMetaData,
                        );
                      }
                    }
                  },
                  icon: Icon(
                    Icons.send,
                    color: IsmChatConfig.chatTheme.chatPageTheme
                            ?.sendButtonTheme?.iconColor ??
                        IsmChatColors.whiteColor,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}
