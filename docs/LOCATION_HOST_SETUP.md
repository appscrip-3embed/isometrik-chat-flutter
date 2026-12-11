# Location attachment — host app setup

How host apps **enable** or **disable** sending location in Isometrik Chat, including App Store / Play Store implications.

**Last updated:** December 2025

## Overview

| Mode | Host `pubspec` | `attachments` | iOS location `Info.plist` | Send location UI |
|------|----------------|---------------|---------------------------|------------------|
| **Disabled** | `isometrik_chat_flutter` only | No `location` | Not required | Hidden |
| **Enabled (default SDK)** | `isometrik_chat_flutter` only | Include `location` | Not required | Built-in static-map picker |
| **Enabled (GPS + live map)** | + `isometrik_chat_flutter_location` | Include `location` | **Required** | Native Google Map + GPS |

Receiving location messages (static map preview in chat) works in the **core SDK** for all hosts.

---

## Disable location (recommended for App Store without location keys)

Use this when the host app must **not** link Core Location or declare location usage strings.

### Steps

1. **Dependencies** — depend only on the core package:

   ```yaml
   dependencies:
     isometrik_chat_flutter: ^<version>   # or path/git
   ```

   Do **not** add `isometrik_chat_flutter_location`.

2. **Do not** call `registerIsmChatLocationModule()` anywhere in the host app.

3. **Chat properties** — omit location from allowed attachments:

   ```dart
   IsmChatPageProperties(
     attachments: const [
       IsmChatAttachmentType.camera,
       IsmChatAttachmentType.gallery,
       IsmChatAttachmentType.document,
       IsmChatAttachmentType.contact,
       // IsmChatAttachmentType.location — omitted
     ],
   )
   ```

   Pass this via `IsmChatApp(chatPageProperties: …)` or set `IsmChatProperties.chatPageProperties` before opening chat.

4. **iOS** — do **not** add `NSLocationWhenInUseUsageDescription` (and related keys) unless another non-chat feature needs them.

5. **Android** — do **not** add `ACCESS_FINE_LOCATION` / `ACCESS_COARSE_LOCATION` for chat-only apps.

6. **Rebuild** — after changing dependencies:

   ```bash
   flutter clean
   flutter pub get
   # iOS
   cd ios && pod install && cd ..
   ```

7. **Verify** — open chat → attachment sheet should have **no** Location tile. Incoming location messages should still show a map thumbnail.

### Optional sanity check (debug)

If you keep a host feature flag, align it with config:

```dart
const hostLocationEnabled = false;
// attachments must not include IsmChatAttachmentType.location when false
```

---

## Enable location — standard (SDK only, no extra package)

Uses the built-in picker: drag static map, search nearby places, send pin. Uses Google Places / Geocoding / Static Maps over **HTTP** (no `geolocator` / Maps SDK in the host binary).

### Steps

1. **Dependencies** — core package only (same as disable):

   ```yaml
   dependencies:
     isometrik_chat_flutter: ^<version>
   ```

2. **Google API key** — set on project config (Places + Geocoding + Static Maps):

   ```dart
   IsmChatProjectConfig(
     // accountId, secrets, projectId, ...
     googleApiKey: '<YOUR_GOOGLE_API_KEY>',
   )
   ```

   Enable **Places API**, **Geocoding API**, and **Maps Static API** for that key in Google Cloud Console.

3. **Enable attachment** in chat properties:

   ```dart
   IsmChatPageProperties(
     attachments: const [
       IsmChatAttachmentType.camera,
       IsmChatAttachmentType.gallery,
       IsmChatAttachmentType.document,
       IsmChatAttachmentType.location,   // enable
       IsmChatAttachmentType.contact,
     ],
   )
   ```

   On web, many hosts omit location (see `example/lib/views/chat_list.dart`: `if (!kIsWeb) IsmChatAttachmentType.location`).

4. **Initialize SDK** as usual — **no** `registerIsmChatLocationModule()` required.

5. **iOS / Android** — no location permission entries required **for this mode** (no device GPS in built-in picker).

6. **Rebuild** and test: attachment sheet → **Location** → picker → send → message appears with map preview.

### Feature-flag pattern (multiple host apps, one codebase)

```dart
class HostChatFlags {
  static const bool locationEnabled = true; // or remote config / flavor
}

IsmChatPageProperties chatPageProperties() => IsmChatPageProperties(
  attachments: [
    IsmChatAttachmentType.camera,
    IsmChatAttachmentType.gallery,
    IsmChatAttachmentType.document,
    if (HostChatFlags.locationEnabled) IsmChatAttachmentType.location,
    IsmChatAttachmentType.contact,
  ],
);
```

---

## Enable location — premium (GPS + live Google Map)

Only for hosts that need **current device location** and an interactive **Google Map** UI. This **links native location APIs** → iOS location usage descriptions are **mandatory**.

### Steps

1. Complete all steps in **Enable location — standard** above.

2. **Add optional package** to host `pubspec.yaml`:

   ```yaml
   dependencies:
     isometrik_chat_flutter: ^<version>
     isometrik_chat_flutter_location:
       path: ../path/to/Flutter_Chat_Sdk/packages/isometrik_chat_flutter_location
       # or published version when available
   ```

3. **Register module** once after `IsmChat.i.initialize`:

   ```dart
   import 'package:isometrik_chat_flutter_location/isometrik_chat_flutter_location.dart';

   await IsmChat.i.initialize(/* ... */);
   registerIsmChatLocationModule();
   ```

   This replaces the built-in picker with the native map screen.

4. **iOS** — add to host `ios/Runner/Info.plist` (see root [README_ios.md](../README_ios.md)):

   - `NSLocationWhenInUseUsageDescription`
   - `NSLocationAlwaysAndWhenInUseUsageDescription`
   - `NSLocationAlwaysUsageDescription`

   In `Podfile`, keep `# 'PERMISSION_LOCATION=1'` commented unless you use `permission_handler` for location.

5. **Android** — in host `AndroidManifest.xml`:

   ```xml
   <uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" />
   <uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION" />
   ```

6. **Optional validation** after init:

   ```dart
   validateIsmChatLocationSetup(hostUsesNativeLocationAddon: true);
   ```

7. **Rebuild** (`flutter clean`, `pod install` on iOS) and test GPS + map.

See also: [packages/isometrik_chat_flutter_location/README.md](../packages/isometrik_chat_flutter_location/README.md).

---

## Troubleshooting

| Symptom | Likely cause | Fix |
|---------|----------------|-----|
| App Store: missing location purpose string | Native location add-on in `pubspec` or another plugin | Remove `isometrik_chat_flutter_location` if using standard mode; or add plist keys if using premium |
| Location tile missing | `location` not in `attachments` | Add `IsmChatAttachmentType.location` |
| Tile visible but picker errors / generic toast | Missing `googleApiKey` or APIs disabled | Set key + enable Places, Geocoding, Static Maps |
| Still shows built-in picker after adding add-on | `registerIsmChatLocationModule()` not called | Call after `initialize` |
| Native map but no GPS | Permissions / plist | iOS strings + Android permissions; user must grant in Settings |

---

## Cursor prompts (copy into host app chat)

Use these in the **host app** workspace (not only in the SDK repo). Adjust paths and file names to match your project.

### Prompt — disable location

```text
Disable Isometrik Chat location sending in this host app:

1. Remove `isometrik_chat_flutter_location` from pubspec.yaml if present.
2. Remove all `registerIsmChatLocationModule()` calls and imports of `isometrik_chat_flutter_location`.
3. Find where `IsmChatPageProperties` / `IsmChatApp` sets `attachments` and remove `IsmChatAttachmentType.location` from the list (use a feature flag defaulting to false if we use flags).
4. Do not add iOS NSLocation* keys for chat-only builds.
5. Run flutter pub get, flutter clean, and ensure chat attachment sheet has no Location tile.

Follow docs in the chat SDK: docs/LOCATION_HOST_SETUP.md (Disable section).
Do not change unrelated chat features.
```

### Prompt — enable location (SDK built-in picker, no extra package)

```text
Enable Isometrik Chat location sending in this host app using the core SDK only (no isometrik_chat_flutter_location):

1. Ensure pubspec depends only on `isometrik_chat_flutter` (no location add-on).
2. Set `googleApiKey` on `IsmChatProjectConfig` if not already set.
3. Add `IsmChatAttachmentType.location` to `IsmChatPageProperties.attachments` (respect kIsWeb if we skip location on web).
4. Do NOT call registerIsmChatLocationModule().
5. Do not add iOS location Info.plist keys unless another feature needs them.
6. Document the feature flag or flavor that controls location if we have multiple app variants.

Follow docs/LOCATION_HOST_SETUP.md (Enable — standard section).
```

### Prompt — enable location (GPS + live Google Map)

```text
Enable premium Isometrik Chat location (GPS + live Google Map) in this host app:

1. Add dependency `isometrik_chat_flutter_location` (path or version per our SDK integration).
2. After `IsmChat.i.initialize`, call `registerIsmChatLocationModule()`.
3. Include `IsmChatAttachmentType.location` in `IsmChatPageProperties.attachments`.
4. Ensure `googleApiKey` is set on `IsmChatProjectConfig`.
5. Add iOS location usage descriptions to Runner/Info.plist per SDK README_ios.md.
6. Add Android ACCESS_FINE_LOCATION and ACCESS_COARSE_LOCATION if missing.
7. Call validateIsmChatLocationSetup(hostUsesNativeLocationAddon: true) after init.

Follow docs/LOCATION_HOST_SETUP.md (Enable — premium section).
```

### Prompt — multi-host: one flag drives everything

```text
We ship multiple host apps from this codebase. Add a single feature flag `chatLocationEnabled` (or use existing remote config) that:

- When false: attachments exclude IsmChatAttachmentType.location; no isometrik_chat_flutter_location dependency; no registerIsmChatLocationModule.
- When true (standard): attachments include location; googleApiKey set; still no location add-on unless `chatNativeLocationMap` is true.
- When true + `chatNativeLocationMap`: add isometrik_chat_flutter_location and registerIsmChatLocationModule; add iOS/Android location permissions.

Centralize this in our chat bootstrap / IsmChat init module. Match SDK docs/LOCATION_HOST_SETUP.md.
```

---

## Related documentation

- [README_ios.md](../README_ios.md) — iOS plist and Podfile (location keys for premium mode)
- [FEATURES.md](./FEATURES.md) — location feature overview
- [packages/isometrik_chat_flutter_location/README.md](../packages/isometrik_chat_flutter_location/README.md) — optional native add-on