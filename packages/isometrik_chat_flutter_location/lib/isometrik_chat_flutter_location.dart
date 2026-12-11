/// Optional location send support for [isometrik_chat_flutter].
///
/// Host apps that enable [IsmChatAttachmentType.location] should depend on
/// this package and call [registerIsmChatLocationModule] once after SDK init.
/// Hosts that disable location should not add this dependency.
library;

export 'src/location_module.dart';
export 'src/location_picker.dart';
export 'src/send_pinned_location.dart';