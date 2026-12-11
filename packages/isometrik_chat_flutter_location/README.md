# isometrik_chat_flutter_location (optional upgrade)

The core SDK already supports **send location** when
`IsmChatAttachmentType.location` is in `IsmChatPageProperties.attachments`
(built-in static-map picker, HTTP Places/Geocoding, **no extra host dependency**).

Add this package **only** if you want:

- Live **Google Map** (not static tiles)
- **Device GPS** (“jump to my location”)

That requires iOS location `Info.plist` strings and Android location permissions.

## Setup

```yaml
dependencies:
  isometrik_chat_flutter: ...
  isometrik_chat_flutter_location:
    path: ... # optional
```

```dart
import 'package:isometrik_chat_flutter_location/isometrik_chat_flutter_location.dart';

await IsmChat.i.initialize(...);
registerIsmChatLocationModule(); // overrides built-in picker
```

Hosts that omit this package only need `googleApiKey` + attachment config.