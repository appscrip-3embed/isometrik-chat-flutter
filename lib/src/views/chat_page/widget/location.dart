import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:get/get.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// show the Forward Message View
class IsmChatLocationWidget extends StatefulWidget {
  const IsmChatLocationWidget({super.key});

  @override
  State<IsmChatLocationWidget> createState() => _IsmLocationWidgetViewState();
}

class _IsmLocationWidgetViewState extends State<IsmChatLocationWidget> {
  final Completer<GoogleMapController> mapController = Completer();
  final ismChatPageController = IsmChatUtility.chatPageController;

  static const CameraPosition _kGooglePlex = CameraPosition(
    target: LatLng(30.7046, 76.7179),
    zoom: 14,
  );

  LatLng? latLng;

  final List<Marker> _markers = <Marker>[];

  Future<void> loadData() async {
    // Permission denied or location services off used to throw out of
    // initState (unhandled), and setState could run after the page closed.
    final Position value;
    try {
      final position = await getUserCurrentLocation();
      if (position == null) return;
      value = position;
    } catch (e, st) {
      IsmChatLog.error('Current location unavailable: $e', st);
      return;
    }
    if (!mounted) return;
    _markers.add(
      Marker(
          markerId: const MarkerId('2'),
          position: LatLng(value.latitude, value.longitude),
          infoWindow: const InfoWindow(title: 'Current Location')),
    );

    var cameraPosition = CameraPosition(
        zoom: 14, target: LatLng(value.latitude, value.longitude));

    final controller = await mapController.future;
    if (!mounted) return;
    await controller
        .animateCamera(CameraUpdate.newCameraPosition(cameraPosition));
    await ismChatPageController.getLocation(
        latitude: value.latitude.toString(),
        longitude: value.longitude.toString());
    if (!mounted) return;
    setState(() {});
  }

  /// Current position, or null when location is off or not permitted.
  Future<Position?> getUserCurrentLocation() async {
    if (!await Geolocator.isLocationServiceEnabled()) return null;
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      return null;
    }
    return Geolocator.getCurrentPosition();
  }

  @override
  void initState() {
    loadData();
    super.initState();
  }

  Future<void> _sendCurrentLocation(IsmChatPageController controller) async {
    final pin = latLng;
    if (pin == null) return;
    await ismChatSendPinnedLocation(
      controller: controller,
      latitude: pin.latitude,
      longitude: pin.longitude,
    );
  }

  Future<void> _sendPlace(IsmChatPageController controller, int index) async {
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
    if (allowed) {
      controller.sendLocation(
          conversationId: controller.conversation?.conversationId ?? '',
          userId: controller.conversation?.opponentDetails?.userId ?? '',
          latitude:
              controller.predictionList[index].geometry?.location?.lat ?? 0,
          longitude:
              controller.predictionList[index].geometry?.location?.lng ?? 0,
          placeId: controller.predictionList[index].placeId ?? '',
          locationName: controller.predictionList[index].name ?? '',
          locationSubName: controller.predictionList[index].vicinity ?? '');
    }
  }

  @override
  Widget build(BuildContext context) => GetX<IsmChatPageController>(
        tag: IsmChat.i.chatPageTag,
        builder: (controller) {
          final groupTheme = IsmChatThemeResolver.groupInfoFromConfig(context);
          final tokens = IsmChatDesignTokens.of(context);
          final headerTheme = IsmChatConfig.chatTheme.chatPageHeaderTheme;
          final barColor = headerTheme?.backgroundColor ??
              IsmChatConfig.chatTheme.primaryColor ??
              tokens.accent;
          final onBar = headerTheme?.iconColor ??
              IsmChatDesignTokens.foregroundFor(barColor);
          return Scaffold(
            backgroundColor: groupTheme.scaffoldBackgroundColor,
            appBar: AppBar(
              backgroundColor: barColor,
              surfaceTintColor: Colors.transparent,
              systemOverlayStyle: headerTheme?.systemUiOverlayStyle,
              titleSpacing: 0,
              actions: <Widget>[
                IconButton(
                  icon: Icon(
                    controller.isSearchSelect
                        ? Icons.close_rounded
                        : Icons.search_rounded,
                    color: onBar,
                  ),
                  onPressed: () async {
                    controller.isSearchSelect = !controller.isSearchSelect;
                    controller.textEditingController.clear();

                    if (!controller.isSearchSelect) {
                      await controller.getLocation(
                          latitude: latLng!.latitude.toString(),
                          longitude: latLng!.longitude.toString());
                    }
                  },
                ),
                IconButton(
                  icon: Icon(Icons.refresh_rounded, color: onBar),
                  onPressed: () async {
                    if (controller.textEditingController.text.isNotEmpty) {
                      controller.isSearchSelect = !controller.isSearchSelect;
                      controller.textEditingController.clear();
                    }

                    await controller.getLocation(
                        latitude: latLng!.latitude.toString(),
                        longitude: latLng!.longitude.toString());
                  },
                ),
              ],
              centerTitle: false,
              title: controller.isSearchSelect
                  ? IsmChatInputField(
                      fillColor: onBar.withValues(alpha: .16),
                      onFieldSubmitted: (input) async {
                        await controller.getLocation(
                            searchKeyword: input,
                            latitude: latLng!.latitude.toString(),
                            longitude: latLng!.longitude.toString());
                      },
                      onChanged: (value) {
                        controller.ismChatDebounce.run(
                          () async {
                            await controller.getLocation(
                                searchKeyword: value.isNotEmpty ? value : '',
                                latitude: latLng!.latitude.toString(),
                                longitude: latLng!.longitude.toString());
                          },
                        );
                      },
                      controller: controller.textEditingController,
                      textInputAction: TextInputAction.search,
                      autofocus: true,
                      cursorColor: onBar,
                      style: tokens.body.copyWith(color: onBar),
                      hint: IsmChatStrings.search,
                      hintStyle: tokens.body
                          .copyWith(color: onBar.withValues(alpha: .7)),
                      borderRadius: 12,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                    )
                  : Text(
                      IsmChatStrings.sendLocation,
                      style:
                          headerTheme?.titleStyle ?? IsmChatStyles.w600White18,
                    ),
              leading: IconButton(
                onPressed: () {
                  controller.isSearchSelect
                      ? controller.isSearchSelect = false
                      : IsmChatRoute.goBack<void>();
                },
                icon: Icon(Icons.adaptive.arrow_back, color: onBar),
              ),
              automaticallyImplyLeading: false,
              elevation: 0,
            ),
            body: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Stack(children: [
                  SizedBox(
                      height: IsmChatDimens.percentHeight(.35),
                      width: IsmChatDimens.percentWidth(1),
                      child: GoogleMap(
                        initialCameraPosition: _kGooglePlex,
                        markers: Set<Marker>.of(_markers),
                        onMapCreated: mapController.complete,
                        myLocationButtonEnabled: false,
                        onCameraMove: (position) {
                          controller.ismChatDebounce.run(() async {
                            latLng = LatLng(position.target.latitude,
                                position.target.longitude);
                            setState(() {});
                          });
                        },
                      )),
                  Positioned(
                    right: IsmChatDesignTokens.gutter,
                    bottom: IsmChatDesignTokens.gutter,
                    child: Material(
                      color: tokens.surface,
                      shape: const CircleBorder(),
                      elevation: 3,
                      shadowColor: Colors.black26,
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () async {
                          await loadData();
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(10),
                          child: Icon(
                            Icons.my_location_rounded,
                            color: tokens.accent,
                            size: 22,
                          ),
                        ),
                      ),
                    ),
                  ),
                ]),
                Flexible(
                  child: SingleChildScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(
                      IsmChatDesignTokens.gutter,
                      16,
                      IsmChatDesignTokens.gutter,
                      24,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (controller.predictionList.isNotEmpty)
                          IsmChatSectionCard(
                            color: groupTheme.surfaceBackgroundColor,
                            children: [
                              IsmChatSettingsTile(
                                icon: Icons.my_location_rounded,
                                title: IsmChatStrings.sendCurrentLocation,
                                subtitle: 'Accurate to 12 meters',
                                titleStyle: groupTheme.listTileTitleTextStyle,
                                subtitleStyle:
                                    groupTheme.listTileSubtitleTextStyle,
                                minHeight: IsmChatDesignTokens.avatarRowHeight,
                                onTap: () => _sendCurrentLocation(controller),
                              ),
                            ],
                          ),
                        IsmChatSectionHeader(
                          title: IsmChatStrings.nearbyPlaces,
                          style: groupTheme.captionTextStyle,
                        ),
                        if (controller.predictionList.isEmpty) ...[
                          const SizedBox(height: 60),
                          if (controller.isLocaionSearch ||
                              _markers.isEmpty) ...[
                            const IsmChatLoadingDialog(),
                          ] else ...[
                            IsmChatEmptyState(
                              icon: Icons.location_off_outlined,
                              title: IsmChatStrings.noDataFound,
                              titleStyle: groupTheme.listTileTitleTextStyle,
                            ),
                          ]
                        ] else
                          IsmChatSectionCard(
                            color: groupTheme.surfaceBackgroundColor,
                            dividerColor: groupTheme.dividerColor,
                            dividerIndent:
                                IsmChatSettingsTile.iconDividerIndent,
                            children: [
                              for (var index = 0;
                                  index < controller.predictionList.length;
                                  index++)
                                IsmChatSettingsTile(
                                  icon: Icons.place_outlined,
                                  iconColor: tokens.textSecondary,
                                  iconBackgroundColor: tokens.surfaceMuted,
                                  title:
                                      controller.predictionList[index].name ??
                                          '',
                                  titleMaxLines: 2,
                                  subtitle:
                                      controller.predictionList[index].vicinity,
                                  titleStyle: groupTheme.listTileTitleTextStyle,
                                  subtitleStyle:
                                      groupTheme.listTileSubtitleTextStyle,
                                  onTap: () => _sendPlace(controller, index),
                                ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ).withUnfocusGestureDetctor(context);
        },
      );
}

/// Reverse geocoder for [ismChatSendPinnedLocation]; tests inject a fake.
typedef IsmChatReverseGeocoder = Future<List<Placemark>> Function(
  double latitude,
  double longitude,
);

/// "Send your current location" flow of [IsmChatLocationWidget].
///
/// Same order as picking a nearby place: resolve the address, close the
/// picker, then run the host's [MessageAllowedConfig] check and send only
/// when it allows. The loader always closes; when no address resolves the
/// user stays on the picker and sees a toast. Returns whether a message was
/// sent.
@visibleForTesting
Future<bool> ismChatSendPinnedLocation({
  required IsmChatPageController controller,
  required double latitude,
  required double longitude,
  IsmChatReverseGeocoder? reverseGeocode,
}) async {
  IsmChatUtility.showLoader();
  List<Placemark>? addresses;
  try {
    addresses = await (reverseGeocode?.call(latitude, longitude) ??
        GeocodingPlatform.instance
            ?.placemarkFromCoordinates(latitude, longitude));
  } catch (error, stackTrace) {
    IsmChatLog.error(error, stackTrace);
  } finally {
    IsmChatUtility.closeLoader();
  }
  if (addresses == null || addresses.isEmpty) {
    IsmChatUtility.showToast(IsmChatStrings.errorGeneric);
    return false;
  }
  final place = addresses.first;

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
    locationName: '${place.name}',
    locationSubName: '${place.subLocality} ${place.subAdministrativeArea}',
  );
  return true;
}
