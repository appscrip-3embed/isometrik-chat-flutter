import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

class IsmChatLocationMessage extends StatelessWidget {
  const IsmChatLocationMessage(this.message, {super.key});

  final IsmChatMessageModel message;

  @override
  Widget build(BuildContext context) {
    // A link the SDK cannot parse (short link, Apple Maps) falls back to the
    // attachment's coordinates instead of throwing in build.
    final attachment = message.attachments?.firstOrNull;
    final latLong = (message.body.isValidUrl ? message.body.tryPosition : null) ??
        LatLng(attachment?.latitude ?? 0, attachment?.longitude ?? 0);
    final data = IsmChatProperties.chatPageProperties.isShowMessageBlur
        ?.call(context, message);
    // Same width cap as document / single image / contact. Inside a narrower
    // parent (reply, thread panel) the card takes the parent's width.
    // Also listed on [IsmChatMessageModel.isWideMediaBubble] so the parent
    // bubble can grow on mobile.
    final maxWidth = IsmChatMediaGridLayout.chatMediaBubbleMaxWidth(
      MediaQuery.sizeOf(context).width,
      isWeb: IsmChatResponsive.isWeb(context),
    );
    return BlurFilter.widget(
      isBlured: data?.shouldBlured ?? false,
      sigmaX: data?.sigmaX ?? 3,
      sigmaY: data?.sigmaY ?? 3,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: SizedBox(
          width: double.infinity,
          child: Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.hardEdge,
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: (IsmChatResponsive.isWeb(context))
                          ? MediaQuery.sizeOf(context).height * .3
                          : MediaQuery.sizeOf(context).height * .2,
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(IsmChatDimens.ten),
                      child: IgnorePointer(
                        child: GoogleMap(
                          initialCameraPosition: CameraPosition(
                            target: latLong,
                            zoom: 16,
                          ),
                          markers: {
                            Marker(
                              markerId: const MarkerId('1'),
                              position: latLong,
                              infoWindow:
                                  const InfoWindow(title: 'Shared Location'),
                            )
                          },
                          myLocationButtonEnabled: false,
                          myLocationEnabled: false,
                          rotateGesturesEnabled: false,
                          scrollGesturesEnabled: false,
                          buildingsEnabled: true,
                          mapToolbarEnabled: false,
                          tiltGesturesEnabled: false,
                          zoomControlsEnabled: false,
                          zoomGesturesEnabled: false,
                          trafficEnabled: false,
                          // Android renders a static bitmap: this map is not interactive, and a
                          // live map view per row is costly while the chat scrolls.
                          liteModeEnabled: true,
                        ),
                      ),
                    ),
                  ),
                  IsmChatDimens.boxHeight4,
                  Material(
                    color: Colors.transparent,
                    child: Padding(
                      padding: IsmChatDimens.edgeInsets4_0,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            message.body.isValidUrl
                                ? message.metaData?.locationAddress ?? ''
                                : message.attachments?.firstOrNull?.title ?? '',
                            style: message.style,
                            textAlign: TextAlign.start,
                          ),
                          Text(
                            message.body.isValidUrl
                                ? message.metaData?.locationSubAddress ?? ''
                                : message.attachments?.firstOrNull?.address ??
                                    '',
                            overflow: TextOverflow.ellipsis,
                            maxLines: 2,
                            textAlign: TextAlign.start,
                            style: (message.sentByMe
                                    ? IsmChatStyles.w400White12
                                    : IsmChatStyles.w400Black12)
                                .copyWith(
                              color: message.style.color,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              if (message.isUploading == true)
                IsmChatUtility.circularProgressBar(IsmChatColors.blackColor,
                    IsmChatConfig.chatTheme.primaryColor),
            ],
          ),
        ),
      ),
    );
  }
}
