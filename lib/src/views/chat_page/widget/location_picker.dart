import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/location/ism_chat_send_pinned_location.dart';
import 'package:isometrik_chat_flutter/src/widgets/ism_chat_static_map_preview.dart';

/// Built-in location send screen (HTTP static map + Places API).
///
/// No `geolocator` / Maps SDK — hosts only enable
/// [IsmChatAttachmentType.location] in [IsmChatPageProperties.attachments].
/// For GPS + interactive Google Map, use optional `isometrik_chat_flutter_location`.
class IsmChatBuiltinLocationPicker extends StatefulWidget {
  const IsmChatBuiltinLocationPicker({super.key});

  @override
  State<IsmChatBuiltinLocationPicker> createState() =>
      _IsmChatBuiltinLocationPickerState();
}

class _IsmChatBuiltinLocationPickerState
    extends State<IsmChatBuiltinLocationPicker> {
  static const _defaultCenter = IsmChatLatLng(30.7046, 76.7179);
  static const _mapZoom = 14;

  IsmChatLatLng _center = _defaultCenter;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refreshNearby());
  }

  Future<void> _refreshNearby() async {
    if (!IsmChatUtility.chatPageControllerRegistered) return;
    await IsmChatUtility.chatPageController.getLocation(
      latitude: _center.latitude.toString(),
      longitude: _center.longitude.toString(),
    );
  }

  void _onMapDrag(DragUpdateDetails details) {
    final scale = 256 * math.pow(2, _mapZoom).toDouble();
    final latDelta = details.delta.dy / scale * 360;
    final lngDelta = -details.delta.dx / scale * 360;
    setState(() {
      _center = IsmChatLatLng(
        _center.latitude - latDelta,
        _center.longitude + lngDelta,
      );
    });
    IsmChatUtility.chatPageController.ismChatDebounce.run(_refreshNearby);
  }

  Future<void> _sendCenter(IsmChatPageController controller) async {
    await ismChatSendPinnedLocation(
      controller: controller,
      latitude: _center.latitude,
      longitude: _center.longitude,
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
    if (!allowed) return;
    controller.sendLocation(
      conversationId: controller.conversation?.conversationId ?? '',
      userId: controller.conversation?.opponentDetails?.userId ?? '',
      latitude: controller.predictionList[index].geometry?.location?.lat ?? 0,
      longitude: controller.predictionList[index].geometry?.location?.lng ?? 0,
      placeId: controller.predictionList[index].placeId ?? '',
      locationName: controller.predictionList[index].name ?? '',
      locationSubName: controller.predictionList[index].vicinity ?? '',
    );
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
              title: controller.isSearchSelect
                  ? IsmChatInputField(
                      fillColor: onBar.withValues(alpha: .16),
                      onFieldSubmitted: (input) async {
                        await controller.getLocation(
                          searchKeyword: input,
                          latitude: _center.latitude.toString(),
                          longitude: _center.longitude.toString(),
                        );
                      },
                      onChanged: (value) {
                        controller.ismChatDebounce.run(
                          () async {
                            await controller.getLocation(
                              searchKeyword: value.isNotEmpty ? value : '',
                              latitude: _center.latitude.toString(),
                              longitude: _center.longitude.toString(),
                            );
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
              actions: [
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
                      await _refreshNearby();
                    }
                  },
                ),
                IconButton(
                  icon: Icon(Icons.refresh_rounded, color: onBar),
                  onPressed: _refreshNearby,
                ),
              ],
              elevation: 0,
            ),
            body: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Stack(
                  alignment: Alignment.center,
                  children: [
                    GestureDetector(
                      onPanUpdate: _onMapDrag,
                      child: SizedBox(
                        height: IsmChatDimens.percentHeight(.35),
                        width: IsmChatDimens.percentWidth(1),
                        child: IsmChatStaticMapPreview(
                          position: _center,
                          height: IsmChatDimens.percentHeight(.35),
                          zoom: _mapZoom,
                        ),
                      ),
                    ),
                    IgnorePointer(
                      child: Icon(
                        Icons.location_on,
                        color: tokens.accent,
                        size: 40,
                      ),
                    ),
                  ],
                ),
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
                        IsmChatSectionCard(
                          color: groupTheme.surfaceBackgroundColor,
                          children: [
                            IsmChatSettingsTile(
                              icon: Icons.pin_drop_outlined,
                              title: IsmChatStrings.sendCurrentLocation,
                              subtitle: IsmChatStrings.sendLocation,
                              titleStyle: groupTheme.listTileTitleTextStyle,
                              subtitleStyle:
                                  groupTheme.listTileSubtitleTextStyle,
                              minHeight: IsmChatDesignTokens.avatarRowHeight,
                              onTap: () => _sendCenter(controller),
                            ),
                          ],
                        ),
                        IsmChatSectionHeader(
                          title: IsmChatStrings.nearbyPlaces,
                          style: groupTheme.captionTextStyle,
                        ),
                        if (controller.predictionList.isEmpty) ...[
                          const SizedBox(height: 60),
                          if (controller.isLocaionSearch)
                            const IsmChatLoadingDialog()
                          else
                            IsmChatEmptyState(
                              icon: Icons.location_off_outlined,
                              title: IsmChatStrings.noDataFound,
                              titleStyle: groupTheme.listTileTitleTextStyle,
                            ),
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