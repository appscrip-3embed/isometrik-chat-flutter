import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/utilities/sdk_event_emitter.dart';

/// Network access for push device-token registration
/// (`/chat/push/device-token[s]`).
///
/// Every call uses the user auth headers
/// ([IsmChatUtility.tokenCommonHeader]), shows no loader, and keeps its
/// errors away from [IsmChatConfig.chatInvalidate]: registration is best
/// effort, and a failure here says nothing about the chat session.
///
/// See also: [IsmChatPushTokenManager], which decides when these run.
class IsmChatPushRepository {
  /// `apiWrapper` is optional and exists for test injection.
  IsmChatPushRepository({IsmChatApiWrapper? apiWrapper})
    : _apiWrapper = apiWrapper ?? IsmChatApiWrapper();

  final IsmChatApiWrapper _apiWrapper;

  /// `POST /chat/push/device-token`. True when the server stored the token.
  Future<bool> registerDeviceToken({
    required String token,
    required String platform,
    required String deviceId,
    required String appVersion,
    required String sdkVersion,
  }) async {
    try {
      final response = await _apiWrapper.post(
        IsmChatAPI.pushDeviceToken,
        payload: {
          'token': token,
          'platform': platform,
          'deviceId': deviceId,
          'appVersion': appVersion,
          'sdkVersion': sdkVersion,
        },
        headers: IsmChatUtility.tokenCommonHeader(),
        notifyInvalidate: false,
      );
      return !response.hasError;
    } catch (e, st) {
      IsmChatSdkEvents.repoError('registerDeviceToken', e, st);
      IsmChatLog.error('registerDeviceToken $e', st);
      return false;
    }
  }

  /// `DELETE /chat/push/device-token?deviceId=`. True when the server
  /// removed the token, or had none for [deviceId] (404).
  Future<bool> unregisterDeviceToken(String deviceId) async {
    try {
      final uri = Uri.parse(
        IsmChatAPI.pushDeviceToken,
      ).replace(queryParameters: {'deviceId': deviceId});
      final response = await _apiWrapper.delete(
        uri.toString(),
        payload: const <String, dynamic>{},
        headers: IsmChatUtility.tokenCommonHeader(),
        notifyInvalidate: false,
      );
      return !response.hasError || response.errorCode == 404;
    } catch (e, st) {
      IsmChatSdkEvents.repoError('unregisterDeviceToken', e, st);
      IsmChatLog.error('unregisterDeviceToken $e', st);
      return false;
    }
  }

  /// `DELETE /chat/push/device-tokens`: removes the token of every device of
  /// this user. True on success, or when none was registered (404).
  Future<bool> unregisterAllDeviceTokens() async {
    try {
      final response = await _apiWrapper.delete(
        IsmChatAPI.pushDeviceTokens,
        payload: const <String, dynamic>{},
        headers: IsmChatUtility.tokenCommonHeader(),
        notifyInvalidate: false,
      );
      return !response.hasError || response.errorCode == 404;
    } catch (e, st) {
      IsmChatSdkEvents.repoError('unregisterAllDeviceTokens', e, st);
      IsmChatLog.error('unregisterAllDeviceTokens $e', st);
      return false;
    }
  }

  /// `GET /chat/push/device-tokens`. The registered devices (tokens masked),
  /// or `null` when the request failed.
  Future<List<IsmChatPushDeviceModel>?> getDeviceTokens() async {
    try {
      final response = await _apiWrapper.get(
        IsmChatAPI.pushDeviceTokens,
        headers: IsmChatUtility.tokenCommonHeader(),
        notifyInvalidate: false,
      );
      if (response.hasError) {
        // No device registered yet.
        return response.errorCode == 404 ? const [] : null;
      }
      return IsmChatPushDeviceModel.listFromResponse(response.data);
    } catch (e, st) {
      IsmChatSdkEvents.repoError('getDeviceTokens', e, st);
      IsmChatLog.error('getDeviceTokens $e', st);
      return null;
    }
  }
}
