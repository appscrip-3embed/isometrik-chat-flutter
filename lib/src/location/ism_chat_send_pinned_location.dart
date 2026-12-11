import 'package:flutter/foundation.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/utilities/ism_chat_geocode_http.dart';

/// Sends the map pin as a location message (built-in picker flow).
@visibleForTesting
Future<bool> ismChatSendPinnedLocation({
  required IsmChatPageController controller,
  required double latitude,
  required double longitude,
  IsmChatReverseGeocoder? reverseGeocode,
}) async {
  IsmChatUtility.showLoader();
  IsmChatReverseGeocodeResult? place;
  try {
    place = await (reverseGeocode?.call(latitude, longitude) ??
        ismChatReverseGeocodeHttp(latitude, longitude));
  } catch (error, stackTrace) {
    IsmChatLog.error(error, stackTrace);
  } finally {
    IsmChatUtility.closeLoader();
  }
  if (place == null) {
    IsmChatUtility.showToast(IsmChatStrings.errorGeneric);
    return false;
  }

  IsmChatRoute.goBack<void>();
  final allowed = await IsmChatProperties
      .chatPageProperties.messageAllowedConfig
      .shouldAllowOutboundSend(
    context:
        IsmChatConfig.kNavigatorKey.currentContext ?? IsmChatConfig.context,
    conversation: controller.conversation,
    customType: IsmChatCustomMessageType.location,
    messageText: controller.chatInputController.text.trim(),
  );
  if (!allowed) return false;

  controller.sendLocation(
    conversationId: controller.conversation?.conversationId ?? '',
    userId: controller.conversation?.opponentDetails?.userId ?? '',
    latitude: latitude,
    longitude: longitude,
    placeId: '',
    locationName: place.name,
    locationSubName: place.subName,
  );
  return true;
}