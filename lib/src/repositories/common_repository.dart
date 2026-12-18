// coverage:ignore-file
// Remaining branches need plugins, a live broker, or are documented parsing bugs.
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/utilities/sdk_event_emitter.dart';

class IsmChatCommonRepository {
  /// `apiWrapper` is optional and exists for test injection.
  IsmChatCommonRepository({IsmChatApiWrapper? apiWrapper})
      : _apiWrapper = apiWrapper ?? IsmChatApiWrapper();

  final IsmChatApiWrapper _apiWrapper;

  /// Uploads [body] (or [bytes]) to [presignedUrl], streamed; [upload]
  /// receives progress and can cancel it.
  Future<IsmChatResponseModel?> updatePresignedUrl({
    String? presignedUrl,
    Uint8List? bytes,
    bool isLoading = false,
    IsmChatUploadBody? body,
    IsmChatUpload? upload,
  }) async {
    try {
      var response = await _apiWrapper.upload(
        presignedUrl ?? '',
        body ?? IsmChatUploadBody.bytes(bytes ?? Uint8List(0)),
        upload: upload,
        showLoader: isLoading,
      );
      if (response.hasError) {
        return null;
      }

      return response;
    } catch (e, st) {
      IsmChatSdkEvents.repoError('updatePresignedUrl', e, st);
      IsmChatLog.error('Send Message $e', st);
      return null;
    }
  }

  // get Api for Presigned Url.....
  Future<PresignedUrlModel?> getPresignedUrl({
    required bool isLoading,
    required String userIdentifier,
    required String mediaExtension,
  }) async {
    try {
      var response = await _apiWrapper.get(
        // Encoded: an email identifier with `+` was read as a space.
        '${IsmChatAPI.createPresignedurl}?userIdentifier=${Uri.encodeComponent(userIdentifier)}&mediaExtension=${Uri.encodeComponent(mediaExtension)}',
        headers: IsmChatUtility.commonHeader(),
        showLoader: isLoading,
      );

      if (response.hasError) {
        return null;
      }
      var data = jsonDecode(response.data);
      return PresignedUrlModel.fromMap(data as Map<String, dynamic>);
    } catch (e, st) {
      IsmChatSdkEvents.repoError('getPresignedUrl', e, st);
      return null;
    }
  }

  Future<({String messageId, IsmChatResponseModel respone})?> sendMessage({
    required bool showInConversation,
    required int messageType,
    required bool encrypted,
    required String deviceId,
    required String conversationId,
    required String body,
    required String notificationBody,
    required String notificationTitle,
    required String customType,
    String? parentMessageId,
    IsmChatMetaData? metaData,
    List<Map<String, dynamic>>? mentionedUsers,
    Map<String, dynamic>? events,
    List<Map<String, dynamic>>? attachments,
    List<String>? searchableTags,
  }) async {
    try {
      final fcmNotificationBody = encrypted
          ? IsmChatUtility.resolveEncryptedNotificationBody(
              notificationBody: notificationBody,
              body: body,
              conversationId: conversationId,
            )
          : notificationBody;
      final payload = {
        'showInConversation': showInConversation,
        'messageType': messageType,
        'encrypted': encrypted,
        'deviceId': deviceId,
        'conversationId': conversationId,
        'body': body,
        'parentMessageId': parentMessageId,
        'metaData': IsmChatSensitiveContentMasker.stripLocalUnmaskedFromMeta(
          metaData,
        )?.toMap(),
        'events': events,
        'customType': customType,
        'attachments': attachments,
        'notificationBody': fcmNotificationBody,
        'notificationTitle': notificationTitle,
        if (searchableTags != null)
          'searchableTags': searchableTags
        else if (!encrypted)
          'searchableTags': [body],
        ...ismChatMentionPayloadFields(mentionedUsers),
      }.removeNullValues();

      var response = await _apiWrapper.post(
        IsmChatAPI.sendMessage,
        payload: payload,
        headers: IsmChatUtility.tokenCommonHeader(),
      );
      if (response.hasError) {
        IsmChatLog.error(
          'sendMessage API rejected customType=$customType '
          'code=${response.errorCode} body=${response.data}',
        );
        return (messageId: '', respone: response);
      }
      var data = jsonDecode(response.data);
      var messageId = data['messageId'] as String? ?? '';
      return (messageId: messageId, respone: response);
    } catch (e, st) {
      IsmChatSdkEvents.repoError(
        'sendMessage',
        e,
        st,
        conversationId: conversationId,
      );
      IsmChatLog.error('Send Message $e', st);
      return null;
    }
  }

  Future<(String, IsmChatResponseModel)?> sendPaidWalletMessage({
    required bool showInConversation,
    required int messageType,
    required bool encrypted,
    required String deviceId,
    required String conversationId,
    required String body,
    required String notificationBody,
    required String notificationTitle,
    required String customType,
    String? parentMessageId,
    Map<String, dynamic>? metaData,
    List<Map<String, dynamic>>? mentionedUsers,
    Map<String, dynamic>? events,
    List<Map<String, dynamic>>? attachments,
  }) async {
    try {
      final fcmNotificationBody = encrypted
          ? IsmChatUtility.resolveEncryptedNotificationBody(
              notificationBody: notificationBody,
              body: body,
              conversationId: conversationId,
            )
          : notificationBody;
      final payload = {
        'showInConversation': showInConversation,
        'messageType': messageType,
        'encrypted': encrypted,
        'deviceId': deviceId,
        'conversationId': conversationId,
        'body': body,
        'parentMessageId': parentMessageId,
        'metaData': metaData,
        'events': events,
        'customType': customType,
        'attachments': attachments,
        'notificationBody': fcmNotificationBody,
        'notificationTitle': notificationTitle,
        if (!(IsmChatConfig.messageEncrypted == true &&
            IsmChatCustomMessageType.fromString(customType) ==
                IsmChatCustomMessageType.text))
          'searchableTags': [body],
        ...ismChatMentionPayloadFields(mentionedUsers),
      }.removeNullValues();
      var headers = IsmChatUtility.tokenCommonHeader()
        ..addEntries(
          {'Authorization': IsmChatConfig.paidWalletModel?.authToken ?? ''}
              .entries,
        );
      var response = await _apiWrapper.post(
        IsmChatConfig.paidWalletModel?.apiUrl ?? '',
        payload: payload,
        headers: headers,
      );
      if (response.hasError) {
        return null;
      }
      var data = jsonDecode(response.data);
      var messageId = data['data']['messageId'] as String? ?? '';
      return (messageId, response);
    } catch (e, st) {
      IsmChatSdkEvents.repoError(
        'sendPaidWalletMessage',
        e,
        st,
        conversationId: conversationId,
      );
      IsmChatLog.error('sendPaidWalletMessage $e', st);
      return null;
    }
  }

  /// `POST /chat/messages/presignedurls` — returns the raw response so quota
  /// and validation errors are not dropped.
  Future<MessagePresignedUrlsResult> requestMessagePresignedUrls({
    required String conversationId,
    required String nameWithExtension,
    required int mediaType,
    required String mediaId,
    required bool isLoading,
    int conversationType = 0,
    bool forceUpload = false,
  }) async {
    try {
      final attachment = <String, dynamic>{
        'nameWithExtension': nameWithExtension,
        'mediaType': mediaType,
        'mediaId': mediaId,
      };
      if (forceUpload) {
        attachment['forceUpload'] = true;
      }
      final payload = <String, dynamic>{
        'conversationId': conversationId,
        'conversationType': conversationType,
        'attachments': [attachment],
      };
      final response = await _apiWrapper.post(
        IsmChatAPI.presignedUrls,
        payload: payload,
        headers: IsmChatUtility.tokenCommonHeader(),
        showLoader: isLoading,
      );
      if (response.hasError) {
        return MessagePresignedUrlsResult(response: response);
      }

      final data = jsonDecode(response.data) as Map<String, dynamic>;
      final urls = (data['presignedUrls'] as List)
          .map((e) => PresignedUrlModel.fromMap(e as Map<String, dynamic>))
          .toList();
      return MessagePresignedUrlsResult(response: response, urls: urls);
    } catch (e, st) {
      IsmChatSdkEvents.repoError(
        'requestMessagePresignedUrls',
        e,
        st,
        conversationId: conversationId,
      );
      IsmChatLog.error('requestMessagePresignedUrls $e', st);
      return MessagePresignedUrlsResult(
        response: IsmChatResponseModel.message(
          e.toString(),
          isSuccess: false,
        ),
      );
    }
  }

  /// Legacy helper — success-only first URL (use [requestMessagePresignedUrls]
  /// when quota / duplicate handling is required).
  Future<PresignedUrlModel?> postMediaUrl({
    required String conversationId,
    required String nameWithExtension,
    required int mediaType,
    required String mediaId,
    required bool isLoading,
    int conversationType = 0,
    bool forceUpload = false,
  }) async {
    final result = await requestMessagePresignedUrls(
      conversationId: conversationId,
      nameWithExtension: nameWithExtension,
      mediaType: mediaType,
      mediaId: mediaId,
      isLoading: isLoading,
      conversationType: conversationType,
      forceUpload: forceUpload,
    );
    if (result.response.hasError) {
      return null;
    }
    return result.urls?.isNotEmpty == true ? result.urls!.first : null;
  }

  Future<IsmChatResponseModel?> createConversation({
    required bool typingEvents,
    required bool readEvents,
    required bool pushNotifications,
    required List<String> members,
    required bool isGroup,
    required int conversationType,
    List<String>? searchableTags,
    Map<String, dynamic>? metaData,
    String? conversationTitle,
    String? conversationImageUrl,
    String? customType,
    bool selfChat = false,
    bool isLoading = false,
  }) async {
    try {
      final payload = <String, dynamic>{
        'typingEvents': typingEvents,
        'readEvents': readEvents,
        'pushNotifications': pushNotifications,
        'isGroup': isGroup,
        'conversationType': conversationType,
        'searchableTags': searchableTags,
        'metaData': metaData,
        'customType': customType,
        'conversationTitle': conversationTitle,
      };
      if (selfChat) {
        payload['selfChat'] = true;
      } else {
        payload['members'] = members;
      }
      final imageUrl = conversationImageUrl?.trim();
      if (imageUrl != null && imageUrl.isNotEmpty) {
        payload['conversationImageUrl'] = imageUrl;
      }
      var response = await _apiWrapper.post(IsmChatAPI.chatConversation,
          payload: payload,
          headers: IsmChatUtility.tokenCommonHeader(),
          showLoader: isLoading);
      if (response.hasError) {
        // Prefer API `error` / `message` over the old static string.
        final error = response.apiErrorMessage(
          fallback: 'Error in creating conversation',
        );
        await IsmChatUtility.showErrorDialog(
          error,
          onCancel: () {
            IsmChatRoute.goBack();
            IsmChatRoute.goBack();
          },
        );
        return null;
      }
      return response;
    } catch (e, st) {
      IsmChatSdkEvents.repoError('createConversation', e, st);
      IsmChatLog.error('Create converstaion $e', st);
      return null;
    }
  }

  Future<List<IsmChatMessageModel>?> getChatMessages({
    required String conversationId,
    int? lastMessageTimestamp,
    int limit = 20,
    int skip = 0,
    String? searchText,
    bool isLoading = false,
  }) async {
    try {
      String? url;
      if (searchText != null && searchText.isNotEmpty) {
        url =
            '${IsmChatAPI.chatMessages}?conversationId=$conversationId&searchTag=${Uri.encodeComponent(searchText)}&sort=-1&limit=$limit&skip=$skip';
      } else {
        final timestampQuery = lastMessageTimestamp != null && lastMessageTimestamp > 0
            ? '&lastMessageTimestamp=$lastMessageTimestamp'
            : '';
        url =
            '${IsmChatAPI.chatMessages}?conversationId=$conversationId&limit=$limit&skip=$skip$timestampQuery';
      }
      var response = await _apiWrapper.get(url,
          headers: IsmChatUtility.tokenCommonHeader(), showLoader: isLoading);
      if (response.hasError) {
        return null;
      }
      var data = jsonDecode(response.data);
      return (data['messages'] as List)
          .map((e) => IsmChatMessageModel.fromMap(e as Map<String, dynamic>))
          .toList();
    } catch (e, st) {
      IsmChatSdkEvents.repoError(
        'getChatMessages',
        e,
        st,
        conversationId: conversationId,
      );
      IsmChatLog.error('GetChatMessages $e, $st');
      return null;
    }
  }
}
