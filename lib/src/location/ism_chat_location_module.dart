import 'package:flutter/foundation.dart';

import 'package:isometrik_chat_flutter/src/res/properties/chat_properties.dart';
import 'package:isometrik_chat_flutter/src/utilities/chat_log.dart';
import 'package:isometrik_chat_flutter/src/utilities/enums.dart';

/// Opens the full-screen location picker.
typedef IsmChatOpenLocationPicker = Future<void> Function();

/// Optional **upgrade** to the native Google Map + GPS picker.
///
/// The core SDK already ships [IsmChatBuiltinLocationPicker] when
/// [IsmChatAttachmentType.location] is in [IsmChatPageProperties.attachments]
/// (HTTP static map + Places API, no extra host dependency or location plist).
///
/// Call [register] only when the host adds `isometrik_chat_flutter_location`
/// and wants device GPS + interactive Google Map.
abstract final class IsmChatLocationModule {
  static IsmChatOpenLocationPicker? _openPicker;

  /// True when the native-map add-on replaced the built-in picker.
  static bool get isRegistered => _openPicker != null;

  static void register(IsmChatOpenLocationPicker openPicker) {
    _openPicker = openPicker;
  }

  @visibleForTesting
  static void unregister() => _openPicker = null;

  static Future<void> openLocationPicker() async {
    final opener = _openPicker;
    if (opener == null) {
      throw StateError('No location opener registered.');
    }
    await opener();
  }
}

bool ismChatLocationAttachmentConfigured() =>
    IsmChatProperties.chatPageProperties.attachments
        .contains(IsmChatAttachmentType.location);

/// Optional sanity check after init (mostly for the native add-on).
void validateIsmChatLocationSetup({required bool hostUsesNativeLocationAddon}) {
  final tileOn = ismChatLocationAttachmentConfigured();
  final registered = IsmChatLocationModule.isRegistered;

  if (hostUsesNativeLocationAddon && !registered) {
    IsmChatLog.error(
      'hostUsesNativeLocationAddon is true but registerIsmChatLocationModule() '
      'was not called.',
    );
  }
  if (!tileOn && hostUsesNativeLocationAddon) {
    IsmChatLog.error(
      'Native location add-on is linked but location is not in attachments — '
      'remove the package or enable the attachment type.',
    );
  }
}