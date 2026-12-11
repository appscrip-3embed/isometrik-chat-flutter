import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

import 'location_picker.dart';

/// Wires the location picker into the core SDK ([IsmChatLocationModule]).
///
/// Call once after [IsmChat.i.initialize]. Safe to call multiple times.
void registerIsmChatLocationModule() {
  IsmChatLocationModule.register(
    () => IsmChatRoute.goToRoute(const IsmChatLocationWidget()),
  );
}