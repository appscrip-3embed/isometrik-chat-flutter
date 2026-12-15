// coverage:ignore-file
// Remaining branches need plugins, a live broker, or are documented parsing bugs.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_contacts/flutter_contacts.dart' hide PermissionStatus;
import 'package:fluttertoast/fluttertoast.dart';
import 'package:gal/gal.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image_picker_android/image_picker_android.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/utilities/sdk_event_emitter.dart';
import 'package:isometrik_chat_flutter/src/utilities/blob_io.dart'
    if (dart.library.html) 'package:isometrik_chat_flutter/src/utilities/blob_html.dart';
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart' as path_provider;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:pointycastle/export.dart' as pc;
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

class IsmChatUtility {
  const IsmChatUtility._();

  static bool isLoading = false;

  /// Reuse one picker — iOS native layer rejects overlapping pick requests.
  static final ImagePicker _imagePicker = ImagePicker();
  static bool _pickMediaInFlight = false;

  /// Below Android 16 image_picker_android defaults to the legacy
  /// `ACTION_GET_CONTENT` picker for [ImagePicker.pickMultipleMedia], launched
  /// with type `*/*` and no working mime filter, so users could pick documents
  /// and audio from the gallery button. The system Photo Picker (backported
  /// via Play services; androidx falls back to `ACTION_OPEN_DOCUMENT` with
  /// `image/*` + `video/*`) restricts selection to images and videos.
  static void _useAndroidPhotoPicker() {
    if (kIsWeb || !Platform.isAndroid) return;
    final platform = ImagePickerPlatform.instance;
    if (platform is ImagePickerAndroid) {
      platform.useAndroidPhotoPicker = true;
    }
  }

  static void hideKeyboard() => FocusManager.instance.primaryFocus?.unfocus();

  static void openKeyboard() =>
      FocusManager.instance.primaryFocus?.requestFocus();

  /// Settled soft-keyboard height per orientation: the space it took below
  /// the composer ([MediaQueryData.viewInsets] bottom plus any bottom padding
  /// still applied with the keyboard up; that padding is 0 on iOS). Composer
  /// panels ([IsmChatComposerPanelSlot]) use it to match the keyboard.
  static final Map<Orientation, double> _keyboardHeights = {};

  /// Smaller insets are accessory / shortcut bars, not a full keyboard.
  static const double _minKeyboardHeight = 150;

  static bool _keyboardHeightsRestored = false;

  /// Records the keyboard area when the keyboard is on screen.
  ///
  /// Kept for host apps. The SDK no longer calls it: during the keyboard
  /// animation it records a partial height. See [recordSettledKeyboardInset].
  static void rememberKeyboardViewInset(BuildContext? context) {
    if (context == null || !context.mounted) return;
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    if (inset >= _minKeyboardHeight) {
      _keyboardHeights[MediaQuery.orientationOf(context)] =
          inset + MediaQuery.paddingOf(context).bottom;
    }
  }

  /// Records the keyboard height once it has finished animating (called by
  /// [IsmChatComposerPanelSlot]) and saves it for the next launch, so composer
  /// panels match the real keyboard.
  static void recordSettledKeyboardInset(
    double inset, {
    Orientation orientation = Orientation.portrait,
  }) {
    if (inset < _minKeyboardHeight) return;
    final known = _keyboardHeights[orientation];
    if (known != null && (known - inset).abs() < 0.5) return;
    _keyboardHeights[orientation] = inset;
    final db = IsmChatConfig.dbWrapper;
    if (db != null) {
      unawaited(db.saveKeyboardHeight(orientation.name, inset));
    }
  }

  /// Loads the keyboard heights saved by earlier launches, once. A height
  /// measured while this loads is newer and wins.
  static Future<void> restoreKeyboardHeights() async {
    final db = IsmChatConfig.dbWrapper;
    if (_keyboardHeightsRestored || db == null) return;
    _keyboardHeightsRestored = true;
    for (final orientation in Orientation.values) {
      final saved = await db.getKeyboardHeight(orientation.name);
      if (saved != null && saved >= _minKeyboardHeight) {
        _keyboardHeights.putIfAbsent(orientation, () => saved);
      }
    }
  }

  /// Full height of the keyboard-area panel (emoji / attachments), including
  /// the home-indicator padding: the measured keyboard height, or the
  /// emoji fallback when no keyboard has been seen yet.
  static double composerPanelHeight(BuildContext context) =>
      composerEmojiPanelBodyHeight(context) +
      MediaQuery.viewPaddingOf(context).bottom;

  /// Resets cached keyboard metrics (tests only).
  @visibleForTesting
  static void resetComposerKeyboardMetricsForTest() {
    _keyboardHeights.clear();
    _keyboardHeightsRestored = false;
  }

  /// Emoji panel body height inside [IsmChatComposerEmojiBoard] (home indicator
  /// padding is applied separately and is not included here).
  static double composerEmojiPanelBodyHeight(BuildContext context) {
    final keyboard = _keyboardHeights[MediaQuery.orientationOf(context)];
    if (keyboard == null) {
      return min(
        IsmChatDimens.twoHundredFifty,
        MediaQuery.sizeOf(context).height / 2,
      );
    }
    return max(keyboard - MediaQuery.viewPaddingOf(context).bottom, 0);
  }

  /// Method for Do Work After Frame Call Back
  static void doLater(VoidCallback? work) {
    WidgetsBinding.instance.addPostFrameCallback((timeStamp) {
      work?.call();
    });
  }

  /// Whether Flutter is currently building widgets.
  ///
  /// Writing GetX Rx values in this phase makes every [GetX] that read that
  /// Rx call `setState` — illegal, and the usual crash when a chat page is
  /// still in the Navigator stack (shared [IsmChatPageController]).
  static bool get isFrameBuilding {
    final phase = SchedulerBinding.instance.schedulerPhase;
    return phase == SchedulerPhase.persistentCallbacks ||
        phase == SchedulerPhase.midFrameMicrotasks;
  }

  /// Completes after the current frame so Rx writes are safe for stacked GetX.
  static Future<void> waitForNextFrame() {
    final completer = Completer<void>();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!completer.isCompleted) {
        completer.complete();
      }
    });
    return completer.future;
  }

  /// Runs [update] now, or after the frame if a build is in progress.
  static void notifyRxSafely(VoidCallback update) {
    if (isFrameBuilding) {
      doLater(update);
    } else {
      update();
    }
  }

  /// Show loader
  static void showLoader() async {
    closeLoader();
    // No navigator yet (headless start, push handler): skip the loader rather
    // than throwing from this fire-and-forget call.
    if (IsmChatContextWidget.tryDialogContext(null) == null) return;
    isLoading = true;
    try {
      await IsmChatContextWidget.showDialogContext(
        content: const IsmChatLoadingDialog(),
        barrierDismissible: false,
      );
    } catch (e, st) {
      isLoading = false;
      IsmChatLog.error('showLoader failed: $e', st);
    }
  }

  static void closeLoader() {
    if (isLoading) {
      isLoading = false;
      IsmChatRoute.goBack();
    }
  }

  /// Show error dialog from response model
  static Future<void> showInfoDialog(
    IsmChatResponseModel data, {
    bool isSuccess = false,
    String? title,
    String? label,
    VoidCallback? onTap,
  }) async {
    if (Get.isDialogOpen ?? false) {
      return;
    }
    await IsmChatContextWidget.showDialogContext(
      content: IsmChatAlertDialogBox(
        title: IsmChatStrings.micePermissionBlock,
        body: IsmChatStrings.micePermissionBlockBody,
        tone: IsmChatDialogTone.warning,
        icon: Icons.mic_off_outlined,
        cancelLabel: IsmChatStrings.okay,
      ),
    );
  }

  static Future<void> showErrorDialog(
    String message, {
    String? title,
    void Function()? onCancel,
    void Function()? onRetry,
  }) async {
    if (IsmChatContextWidget.tryDialogContext() == null) {
      return;
    }
    await IsmChatContextWidget.showDialogContext(
      content: IsmChatAlertDialogBox(
        title: title ?? IsmChatStrings.errorTitle,
        body: message,
        tone: IsmChatDialogTone.warning,
        cancelLabel: IsmChatStrings.okay,
        onCancel: onCancel,
        actionLabels: onRetry == null ? null : [IsmChatStrings.tryAgain],
        callbackActions: onRetry == null ? null : [onRetry],
      ),
    );
  }

  /// Returns true if the internet connection is available.
  static Future<bool> get isNetworkAvailable async {
    final result = await Connectivity().checkConnectivity();
    return result.any((e) => [
          ConnectivityResult.mobile,
          ConnectivityResult.wifi,
          ConnectivityResult.ethernet,
        ].contains(e));
  }

  /// common header for All api
  static Map<String, String> commonHeader() {
    var header = <String, String>{
      'Content-Type': 'application/json',
      'licenseKey': IsmChatConfig.communicationConfig.projectConfig.licenseKey,
      'appSecret': IsmChatConfig.communicationConfig.projectConfig.appSecret,
      'userSecret': IsmChatConfig.communicationConfig.projectConfig.userSecret,
    };

    return header;
  }

  /// Token common Header for All api
  static Map<String, String> tokenCommonHeader() {
    var header = <String, String>{
      'Content-Type': 'application/json',
      'licenseKey': IsmChatConfig.communicationConfig.projectConfig.licenseKey,
      'appSecret': IsmChatConfig.communicationConfig.projectConfig.appSecret,
      'userToken': IsmChatConfig.communicationConfig.userConfig.userToken,
    };

    return header;
  }

  /// Token common Header for All api
  static Map<String, String> accessTokenCommonHeader({
    bool isDefaultContentType = false,
  }) {
    var header = <String, String>{
      'licenseKey': IsmChatConfig.communicationConfig.projectConfig.licenseKey,
      'appSecret': IsmChatConfig.communicationConfig.projectConfig.appSecret,
      'userToken': IsmChatConfig.communicationConfig.userConfig.userToken,
      'Authorization':
          IsmChatConfig.communicationConfig.userConfig.accessToken ?? ''
    };
    if (isDefaultContentType == true) {
      header.addAll({
        'Content-Type': 'application/json',
      });
    }

    return header;
  }

  /// Obfuscates [body] for the `messageEncrypted` option.
  ///
  /// **Not end-to-end encryption.** The key is derived only from
  /// [conversationId], which the server and every recipient already know, so
  /// this hides text from casual inspection but not from the backend or
  /// anyone holding the payload. Real confidentiality needs per-user keys and
  /// a key exchange.
  static String encryptMessage(String body, String conversationId) {
    if (conversationId.isEmpty) return body;
    // AES-GCM must never reuse a nonce under the same key: a fresh random
    // 96-bit IV per message.
    final iv = Uint8List.fromList(
      List<int>.generate(12, (_) => _secureRandom.nextInt(256)),
    );
    final encrypted = _aesGcm(
      forEncryption: true,
      conversationId: conversationId,
      iv: iv,
      input: Uint8List.fromList(utf8.encode(body)),
    );
    return '${base64Encode(iv)}:${base64Encode(encrypted)}';
  }

  static final Random _secureRandom = Random.secure();

  /// AES-256-GCM with a 128-bit tag and no associated data, keyed by
  /// SHA-256 of [conversationId]: byte-for-byte what the `encrypt` package
  /// produced, so messages sent or stored before the switch still decrypt.
  /// Throws when the tag does not verify.
  static Uint8List _aesGcm({
    required bool forEncryption,
    required String conversationId,
    required Uint8List iv,
    required Uint8List input,
  }) {
    final key = Uint8List.fromList(
      sha256.convert(utf8.encode(conversationId)).bytes,
    );
    final cipher = pc.GCMBlockCipher(pc.AESEngine())
      ..init(
        forEncryption,
        pc.AEADParameters(pc.KeyParameter(key), 128, iv, Uint8List(0)),
      );
    return cipher.process(input);
  }

  static String decryptMessage(String body, String conversationId) {
    if (conversationId.isEmpty) return body;
    final parts = body.split(':');
    if (parts.length != 2) return body;
    // Runs for every message on every database decode and in reply quotes on
    // every build: SHA-256 + AES-GCM in pure Dart, or a thrown exception for
    // plain text with one colon ("at 10:30"). Remember recent results.
    final cacheKey = '$conversationId\u0000$body';
    final cached = _decryptedBodies.remove(cacheKey);
    if (cached != null) {
      _decryptedBodies[cacheKey] = cached; // most recently used
      return cached;
    }
    String result;
    try {
      final decrypted = _aesGcm(
        forEncryption: false,
        conversationId: conversationId,
        iv: base64Decode(parts[0]),
        input: base64Decode(parts[1]),
      );
      result = utf8.decode(decrypted, allowMalformed: true);
    } catch (_) {
      result = body;
    }
    _decryptedBodies[cacheKey] = result;
    if (_decryptedBodies.length > _decryptedBodiesMax) {
      _decryptedBodies.remove(_decryptedBodies.keys.first);
    }
    return result;
  }

  /// Recent [decryptMessage] results, least recently used first.
  static final Map<String, String> _decryptedBodies = <String, String>{};
  static const int _decryptedBodiesMax = 1000;

  /// Alert copy for a document.
  ///
  /// Web and the app keep the file name in the message body (`report.pdf`) so
  /// the bubble can show it. In-app notifications were reading that body and
  /// showing the file name. Use this so the alert says "Document" instead.
  /// A real caption (body that is not the file name) is left as-is.
  ///
  /// Reuse from MQTT local alerts. Do not use it for the chat bubble title —
  /// that still reads the attachment name.
  static String resolveDocumentNotificationBody({
    required String body,
    String? attachmentName,
    String? notificationBody,
  }) {
    final content = body.trim();
    final name = (attachmentName ?? '').trim();
    final notification = (notificationBody ?? '').trim();
    final isFileName = content.isNotEmpty &&
        (content == name || looksLikeDocumentFileName(content));
    if (!isFileName) {
      if (content.isNotEmpty) return content;
      if (notification.isNotEmpty &&
          !looksLikeDocumentFileName(notification)) {
        return notification;
      }
    }
    return IsmChatStrings.document;
  }

  /// Whether [value] looks like a document file name (e.g. `report.pdf`).
  static bool looksLikeDocumentFileName(String value) {
    final lower = value.trim().toLowerCase();
    const extensions = <String>[
      '.pdf',
      '.doc',
      '.docx',
      '.xls',
      '.xlsx',
      '.ppt',
      '.pptx',
      '.txt',
      '.csv',
      '.rtf',
    ];
    return extensions.any(lower.endsWith);
  }

  /// Truncates notification preview text for FCM / local notifications.
  static String truncateNotificationBody(String text, {int maxLength = 10}) {
    if (text.length <= maxLength) return text;
    return '${text.substring(0, maxLength)}...';
  }

  /// Builds FCM-safe notification body for encrypted messages.
  ///
  /// If [notificationBody] was set to the encrypted [body], decrypts it first.
  /// Always returns a truncated plaintext preview.
  static String resolveEncryptedNotificationBody({
    required String notificationBody,
    required String body,
    required String conversationId,
  }) {
    final plain = notificationBody == body
        ? decryptMessage(body, conversationId)
        : notificationBody;
    return truncateNotificationBody(plain);
  }

  /// FCM / push notification title for outgoing messages.
  ///
  /// Same rule as local MQTT notifications ([resolveMessageNotificationTitle]):
  /// 1. Prefer conversationTitle when present (group chats)
  /// 2. Prefer sender full name (first + last) for 1:1
  /// 3. Fall back to [senderUserName]
  static String resolveSendNotificationTitle({
    IsmChatConversationModel? conversation,
    String? conversationId,
    UserDetails? senderDetails,
    required String senderUserName,
  }) {
    final title = conversation?.conversationTitle?.trim() ?? '';
    if (title.isNotEmpty) return title;

    final id = conversationId ?? conversation?.conversationId ?? '';
    if (id.isNotEmpty && conversationControllerRegistered) {
      final cached =
          conversationController.getConversation(id)?.conversationTitle?.trim();
      if (cached != null && cached.isNotEmpty) return cached;
    }

    final details = senderDetails ??
        (conversationControllerRegistered
            ? conversationController.userDetails
            : null);
    if (details != null) {
      final fullName =
          '${details.metaData?.firstName ?? ''} ${details.metaData?.lastName ?? ''}'
              .trim();
      if (fullName.isNotEmpty) return fullName;
      final custom = details.metaData?.customMetaData;
      if (custom != null) {
        final customFull =
            '${custom['firstName'] ?? ''} ${custom['lastName'] ?? ''}'.trim();
        if (customFull.isNotEmpty) return customFull;
      }
    }

    // Members list often has richer metaData for the logged-in user.
    final userId = IsmChatConfig.communicationConfig.userConfig.userId;
    final members = conversation?.members;
    if (members != null && userId.isNotEmpty) {
      for (final member in members) {
        if (member.userId == userId) {
          final fullName =
              '${member.metaData?.firstName ?? ''} ${member.metaData?.lastName ?? ''}'
                  .trim();
          if (fullName.isNotEmpty) return fullName;
          break;
        }
      }
    }

    return senderUserName;
  }

  /// Shared toast helper — uses the platform native toast on mobile.
  /// All call sites should use this helper rather than [Fluttertoast] directly.
  static void showToast(String message, {int timeOutInSec = 1}) {
    if (kIsWeb) {
      Fluttertoast.showToast(
        msg: message,
        toastLength: Toast.LENGTH_SHORT,
        gravity: ToastGravity.BOTTOM,
        timeInSecForIosWeb: timeOutInSec,
        webBgColor: '#323232',
        webPosition: 'center',
      );
      return;
    }

    Fluttertoast.showToast(
      msg: message,
      toastLength: Toast.LENGTH_SHORT,
      gravity: ToastGravity.BOTTOM,
      timeInSecForIosWeb: timeOutInSec,
    );
  }

  /// Truncates multi-select picker results to [IsmChatConstants.maxOutboundPickerAttachments].
  /// Reuse for gallery, document, or any future multi-attachment pickers.
  static List<T> clampOutboundPickerSelection<T>(List<T> items) {
    final max = IsmChatConstants.maxOutboundPickerAttachments;
    if (items.length <= max) {
      return items;
    }
    IsmChatUtility.showToast(IsmChatStrings.maxPickerAttachmentsReached);
    return items.sublist(0, max);
  }

  static Future<List<XFile?>> pickMedia(ImageSource source,
      {bool isVideoAndImage = false}) async {
    if (_pickMediaInFlight) {
      return [];
    }
    _pickMediaInFlight = true;
    try {
      _useAndroidPhotoPicker();
      List<XFile?> result;

      if (isVideoAndImage) {
        result = await _imagePicker.pickMultipleMedia(
          imageQuality: 25,
          requestFullMetadata: true,
          limit: IsmChatConstants.maxOutboundPickerAttachments,
        );
      } else {
        result = [
          await _imagePicker.pickImage(
            imageQuality: 25,
            source: source,
          )
        ];
      }

      if (result.isEmpty) {
        return [];
      }
      if (isVideoAndImage) {
        return result;
      }
      var croppedFile = await ImageCropper().cropImage(
        sourcePath: result.first?.path ?? '',
        compressQuality: 100,
        uiSettings: [
          AndroidUiSettings(
            toolbarTitle: 'Cropper'.tr,
            toolbarColor: IsmChatColors.blackColor,
            toolbarWidgetColor: IsmChatColors.whiteColor,
            initAspectRatio: CropAspectRatioPreset.original,
            lockAspectRatio: false,
            cropStyle: CropStyle.circle,
          ),
          IOSUiSettings(
            title: 'Cropper',
            cropStyle: CropStyle.circle,
          ),
          WebUiSettings(
            context: IsmChatConfig.kNavigatorKey.currentContext ??
                IsmChatConfig.context,
          ),
        ],
      );

      if (croppedFile != null) {
        return [XFile(croppedFile.path)];
      }
      return [];
    } on PlatformException catch (e, st) {
      // Double-taps or dismiss + pick racing the iOS picker surface.
      if (e.code != 'multiple_request') {
        IsmChatLog.error('pickMedia: $e', st);
      }
      return [];
    } finally {
      _pickMediaInFlight = false;
    }
  }

  /// Returns text representation of a provided bytes value (e.g. 1kB, 1GB)
  static String formatBytes(int size, [int fractionDigits = 2]) {
    if (size <= 0) return '0 B';
    final multiple = (log(size) / log(1024)).floor();
    return '${(size / pow(1024, multiple)).toStringAsFixed(fractionDigits)} ${[
      'B',
      'KB',
      'MB',
      'GB',
      'TB',
      'PB',
      'EB',
      'ZB',
      'YB'
    ][multiple]}';
  }

  /// Formats [size] with decimal (SI) units: 1 KB = 1000 B, 1 MB = 1_000_000 B.
  ///
  /// Use for figures from the storage-quota API ([IsmChatStorageUsageModel]
  /// `usedBytes`, `quotaBytes`, `remainingBytes`, `maxFileSizeBytes`, charged
  /// [IsmChatQuotaMediaModel.size], delete `freedBytes`, etc.). Those limits
  /// and totals are defined in decimal megabytes on the server.
  /// [formatBytes] uses 1024-based units and would show 200_000_000 as 190.73 MB.
  static String formatBytesDecimal(int size, [int fractionDigits = 2]) {
    if (size <= 0) return '0 B';
    const units = [
      'B',
      'KB',
      'MB',
      'GB',
      'TB',
      'PB',
      'EB',
      'ZB',
      'YB',
    ];
    final multiple = (log(size) / log(1000)).floor().clamp(0, units.length - 1);
    final value = size / pow(1000, multiple);
    final text = (value - value.round()).abs() < 0.001
        ? value.round().toString()
        : value.toStringAsFixed(fractionDigits);
    return '$text ${units[multiple]}';
  }

  /// Returns data size representation of a provided file
  static Future<String> fileToSize(File file) async {
    Uint8List? bytes;
    try {
      bytes = file.readAsBytesSync();
    } catch (_) {
      try {
        bytes = Uint8List.fromList(
            await File.fromUri(Uri.parse(file.path)).readAsBytes());
      } catch (e, st) {
        IsmChatLog.error('Failed to read file: ${file.path}', st);
        return '0 B'; // Return default value
      }
    }

    // If bytes is empty, return default value
    if (bytes.isEmpty) {
      return '0 B';
    }

    var dataSize = IsmChatUtility.formatBytes(
      bytes.length,
    );
    return dataSize;
  }

  /// Returns data size representation of a provided file
  static Future<String> bytesToSize(List<int> bytes) async {
    var dataSize = IsmChatUtility.formatBytes(
      bytes.length,
    );
    return dataSize;
  }

  static Future<Uint8List> fetchBytesFromBlobUrl(String blobUrl) async {
    final response = await http.get(Uri.parse(blobUrl));
    if (response.statusCode == 200) {
      return response.bodyBytes;
    } else {
      return Uint8List(0);
      // throw Exception('Failed to fetch bytes from Blob URL');
    }
  }

  /// Folder under the app documents directory that holds downloaded chat
  /// attachments. Removed on logout by [clearDownloadedFiles].
  static const String downloadsFolderName = 'ism_chat_downloads';

  /// Local copy of a chat attachment, downloaded once when [urlPath] is an
  /// `http(s)` URL. A local [urlPath] is returned unchanged.
  ///
  /// [fileName] comes from the message, so the sender chooses it. Only its
  /// last path segment is used, and every URL gets its own folder under
  /// [downloadsFolderName]. A name such as `../x` or
  /// `<db>/<db>_conversation.hive` therefore cannot reach the chat database or
  /// any other app file (which Open/Share would then hand to another app), and
  /// two different files with the same name no longer open each other.
  ///
  /// Throws when the download fails or the server answers with a non-2xx
  /// status, instead of saving the error page as the file.
  static Future<File> makeDirectoryWithUrl({
    required String urlPath,
    required String fileName,
  }) async {
    final uri = Uri.tryParse(urlPath.trim());
    final isRemote =
        uri != null && (uri.scheme == 'http' || uri.scheme == 'https');
    if (!isRemote) {
      return File(urlPath);
    }
    final documentsDir =
        (await path_provider.getApplicationDocumentsDirectory()).path;
    final urlKey =
        sha256.convert(utf8.encode(urlPath.trim())).toString().substring(0, 24);
    final folder = Directory('$documentsDir/$downloadsFolderName/$urlKey');
    final file = File(
      '${folder.path}/${safeFileName(
        fileName,
        fallback: safeFileName(uri.pathSegments.lastOrNull ?? ''),
      )}',
    );
    if (await file.exists() && await file.length() > 0) {
      return file;
    }
    final response = await http.get(uri).timeout(const Duration(minutes: 5));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw HttpException(
        'Attachment download failed (${response.statusCode})',
        uri: uri,
      );
    }
    await folder.create(recursive: true);
    // Write under a temporary name first: an interrupted write must not leave
    // a truncated file that the next tap opens as the cached copy.
    final partial = File('${file.path}.part');
    await partial.writeAsBytes(response.bodyBytes, flush: true);
    return partial.rename(file.path);
  }

  /// A single, safe file name built from [name], which may come from another
  /// user: path separators and reserved characters are replaced, leading dots
  /// removed (no `..`, no hidden files) and the length capped with the
  /// extension kept. Returns [fallback] (or `file`) when nothing is left.
  static String safeFileName(String name, {String fallback = 'file'}) {
    var safe = name
        .split(RegExp(r'[/\\]'))
        .last
        .replaceAll(RegExp(r'[\x00-\x1F\x7F:*?"<>|]'), '_')
        .trim()
        .replaceFirst(RegExp(r'^\.+'), '')
        .trim();
    const maxLength = 120;
    if (safe.length > maxLength) {
      final dot = safe.lastIndexOf('.');
      final ext = dot > 0 && safe.length - dot <= 10 ? safe.substring(dot) : '';
      safe = '${safe.substring(0, maxLength - ext.length)}$ext';
    }
    if (safe.isEmpty) {
      return fallback.isEmpty ? 'file' : fallback;
    }
    return safe;
  }

  /// Deletes every attachment downloaded by [makeDirectoryWithUrl]. Called on
  /// logout so the next account on this device cannot open them.
  static Future<void> clearDownloadedFiles() async {
    if (kIsWeb) return;
    try {
      final documentsDir =
          (await path_provider.getApplicationDocumentsDirectory()).path;
      final folder = Directory('$documentsDir/$downloadsFolderName');
      if (await folder.exists()) {
        await folder.delete(recursive: true);
      }
    } catch (e, st) {
      IsmChatLog.error('Clearing downloaded chat files failed: $e', st);
    }
  }

  /// Drops the cache of decrypted message bodies (see [decryptMessage]).
  /// Called on logout so plaintext of the previous account is not kept.
  static void clearDecryptedBodiesCache() => _decryptedBodies.clear();

  /// The map link to open for a location message, or `null` when it has none
  /// that is safe to open.
  ///
  /// The body and attachment URL come from the sender, and the bubble looks
  /// like a map, so a crafted message could otherwise open a phishing page or
  /// another app's deep link (`upi://pay?...`, `intent://...`) from a tap on
  /// "a location". Only an `http(s)` link to a known map service is used as
  /// is (it keeps the place id); otherwise a Google Maps link is built from
  /// the attachment coordinates.
  static Uri? locationMessageUri(IsmChatMessageModel message) {
    final attachment = message.attachments?.firstOrNull;
    for (final candidate in [message.body, attachment?.mediaUrl ?? '']) {
      final uri = Uri.tryParse(candidate.trim());
      if (uri != null && isMapServiceLink(uri)) return uri;
    }
    final lat = attachment?.latitude;
    final lng = attachment?.longitude;
    // Missing coordinates are parsed as 0, so (0, 0) means "none".
    if (lat == null ||
        lng == null ||
        !lat.isFinite ||
        !lng.isFinite ||
        lat.abs() > 90 ||
        lng.abs() > 180 ||
        (lat == 0 && lng == 0)) {
      return null;
    }
    return Uri.https('www.google.com', '/maps/search/', {
      'api': '1',
      'query': '$lat,$lng',
    });
  }

  /// Whether [uri] is an `http(s)` link to a map service (Google Maps, Apple
  /// Maps, OpenStreetMap). Generic shorteners and Google's `/url` redirect
  /// are not accepted.
  static bool isMapServiceLink(Uri uri) {
    if (uri.scheme != 'https' && uri.scheme != 'http') return false;
    final host = uri.host.toLowerCase();
    final path = uri.path.toLowerCase();
    if (host == 'maps.google.com' ||
        host == 'maps.apple.com' ||
        host == 'maps.app.goo.gl' ||
        host == 'openstreetmap.org' ||
        host == 'www.openstreetmap.org') {
      return true;
    }
    return (host == 'google.com' || host == 'www.google.com') &&
        (path == '/maps' || path.startsWith('/maps/'));
  }

  /// call function for permission for local storage
  static Future<bool> requestPermission(Permission permission) async {
    if (await permission.isGranted) {
      return true;
    } else {
      var result = await permission.request();

      if (result == PermissionStatus.granted) {
        return true;
      }
    }
    return false;
  }

  /// When a permission is **permanently denied / restricted** the OS will not
  /// show the permission prompt again. In that case we should guide the user
  /// to Settings (otherwise repeatedly tapping the action feels "broken").
  ///
  /// Returns `true` if a Settings dialog was shown, `false` otherwise.
  static Future<bool> showSettingsDialogIfPermanentlyDenied(
    Permission permission, {
    required String title,
    required String message,
  }) async {
    final status = await permission.status;
    // Note: `isLimited` (iOS) still grants partial access and is usable,
    // so we do NOT treat it as "blocked".
    final isBlocked = status.isPermanentlyDenied || status.isRestricted;

    if (!isBlocked) return false;

    // Avoid stacking dialogs.
    if (Get.isDialogOpen ?? false) return true;

    await IsmChatContextWidget.showDialogContext(
      content: IsmChatAlertDialogBox(
        title: title,
        body: message,
        tone: IsmChatDialogTone.info,
        icon: Icons.lock_outline_rounded,
        cancelLabel: IsmChatStrings.cancel,
        actionLabels: [IsmChatStrings.openSettings],
        callbackActions: [
          () async {
            await openAppSettings();
          },
        ],
      ),
    );
    return true;
  }

  static Widget circularProgressBar(
          [Color? backgroundColor, Color? animatedColor, double? value]) =>
      DecoratedBox(
        decoration: BoxDecoration(
          color: backgroundColor?.applyIsmOpacity(.5),
          borderRadius: BorderRadius.circular(15),
        ),
        child: CircularProgressIndicator(
          value: value,
          backgroundColor: animatedColor,
          valueColor: AlwaysStoppedAnimation(
            backgroundColor?.applyIsmOpacity(.5),
          ),
        ),
      );

  static Future<Uint8List> urlToUint8List(String url) async {
    var response = await http.get(Uri.parse(url));
    final bytes = response.bodyBytes;
    return bytes;
  }

  static void dialNumber(String phoneNumber) async {
    var number = Uri(
      scheme: 'tel',
      path: phoneNumber,
    );
    if (await canLaunchUrl(number)) {
      await launchUrl(number);
    }
  }

  static void toSMS(String phoneNumber, [String? body]) async {
    Uri? sms;
    if (body != null) {
      sms = Uri.parse('sms:$phoneNumber?body=$body');
    } else {
      sms = Uri(
        scheme: 'sms',
        path: phoneNumber,
      );
    }

    if (await canLaunchUrl(sms)) {
      await launchUrl(sms);
    }
  }

  /// Opens the platform contact-save UI with [contact] pre-filled.
  ///
  /// - **Android / iOS:** native "new contact" screen via
  ///   `FlutterContacts.native.showCreator` (no contacts read permission needed).
  ///   flutter_contacts 2.x replaced `openExternalInsert` with this call.
  /// - **Web:** downloads a `.vcf` file the user can import into their address book.
  static Future<void> openContactSaveScreen(Contact contact) async {
    if (kIsWeb) {
      _downloadContactVCard(contact);
      return;
    }

    try {
      await FlutterContacts.native.showCreator(contact: contact);
    } on PlatformException catch (e, st) {
      IsmChatLog.error('openContactSaveScreen: $e', st);
      await _shareContactVCard(contact);
    } catch (e, st) {
      IsmChatLog.error('openContactSaveScreen: $e', st);
      showToast('Unable to open contacts');
    }
  }

  /// vCard text for download and share.
  ///
  /// flutter_contacts 2.x removed `Contact.toVCard()`. Export lives on
  /// `FlutterContacts.vCard`.
  static String _contactVCard(Contact contact) =>
      FlutterContacts.vCard.export(contact);

  static void _downloadContactVCard(Contact contact) {
    final vCard = _contactVCard(contact);
    final displayName = contact.safeDisplayName;
    final fileName = displayName.isNotEmpty
        ? '${displayName.replaceAll(RegExp(r'[^\w\s-]'), '').trim()}.vcf'
        : 'contact.vcf';
    IsmChatBlob.fileDownloadWithBytes(
      utf8.encode(vCard),
      downloadName: fileName,
    );
    showToast(IsmChatStrings.addToContact);
  }

  /// Share a vCard when the native insert screen is unavailable.
  static Future<void> _shareContactVCard(Contact contact) async {
    try {
      final dir = await getTemporaryDirectory();
      final file = File(join(dir.path, 'contact.vcf'));
      await file.writeAsString(_contactVCard(contact));
      await SharePlus.instance.share(
        ShareParams(files: [XFile(file.path)]),
      );
    } catch (e, st) {
      IsmChatLog.error('_shareContactVCard: $e', st);
      showToast('Unable to open contacts');
    }
  }

  static Future<bool> requestForGallery({bool toAlbum = false}) async {
    final hasAccess = await Gal.hasAccess(toAlbum: toAlbum);
    if (hasAccess) return true;
    return Gal.requestAccess(toAlbum: toAlbum);
  }

  static Future<Uint8List> getUint8ListFromUrl(
    String url, {
    InternetFileProgress? progress,
    String method = 'GET',
  }) async {
    final completer = Completer<Uint8List>();
    final httpClient = http.Client();
    // The client was never closed, and an S3 403/404 XML body came back as
    // the "file" bytes.
    void fail(Object error, [StackTrace? stackTrace]) {
      httpClient.close();
      if (!completer.isCompleted) completer.completeError(error, stackTrace);
    }

    final request = http.Request(method, Uri.parse(url));
    final response = httpClient.send(request);
    final bytes = BytesBuilder(copy: false);
    var receivedLength = 0;
    response.asStream().listen((http.StreamedResponse request) {
      if (request.statusCode < 200 || request.statusCode >= 300) {
        fail(http.ClientException(
          'Download failed with HTTP ${request.statusCode}',
          Uri.tryParse(url),
        ));
        return;
      }
      request.stream.listen(
        (List<int> chunk) {
          receivedLength += chunk.length;
          final contentLength = request.contentLength ?? receivedLength;
          progress?.call(receivedLength, contentLength);

          bytes.add(chunk);
        },
        onDone: () {
          httpClient.close();
          if (!completer.isCompleted) completer.complete(bytes.takeBytes());
        },
        onError: fail,
        cancelOnError: true,
      );
    }, onError: fail);
    return completer.future;
  }

  static Future<void> downloadMediaFromLocalPath({
    required String url,
    bool isVideo = false,
    String? albumName,
  }) async {
    try {
      if (isVideo) {
        await _putVideoToGallery(url, albumName: albumName);
      } else {
        await Gal.putImage(
          url,
          album: albumName ?? 'IsmChat',
        );
      }
      IsmChatUtility.showToast('Save your media');
    } on GalException catch (e, st) {
      IsmChatLog.error('downloadMediaFromLocalPath error: $e', st);
      showToast('Unable to save media');
    } catch (e, st) {
      IsmChatLog.error('downloadMediaFromLocalPath error: $e', st);
      showToast('Unable to save media');
    }
  }

  static Future<void> downloadMediaFromNetworkPath({
    required String url,
    bool isVideo = false,
    String? albumName,
    String fileName = '',
    String extension = '',
    required Function(int) downloadProgrees,
  }) async {
    try {
      final fallbackExtension =
          extension.isNotEmpty ? extension : (isVideo ? 'mp4' : 'jpg');
      final resolvedName = ensureFileExtension(
        resolveSaveFileName(
          fileName: fileName,
          url: url,
          extension: fallbackExtension,
        ),
        fallbackExtension,
      );
      final path = join(Directory.systemTemp.path, resolvedName);
      final dio = IsmChatMediaHttp.createDio();
      final res = await dio.download(
        url,
        path,
        onReceiveProgress: (count, total) async {
          if (total <= 0) return;
          var percentage = ((count / total) * 100).floor();
          downloadProgrees.call(percentage);
        },
      );
      if (res.statusCode == 200) {
        final file = File(path);
        if (!await file.exists() || await file.length() == 0) {
          showToast('Unable to save media');
          return;
        }

        if (isVideo) {
          await _putVideoToGallery(path, albumName: albumName);
        } else {
          await Gal.putImage(
            path,
            album: albumName ?? 'IsmChat',
          );
        }

        IsmChatUtility.showToast('Save your media');
      } else {
        showToast('Unable to save media');
      }
    } on GalException catch (e, st) {
      IsmChatLog.error('downloadMediaFromNetworkPath Gal error: $e', st);
      showToast('Unable to save media');
    } catch (e, st) {
      IsmChatLog.error('downloadMediaFromNetworkPath error: $e', st);
      showToast('Unable to save media');
    }
  }

  /// ponytail: Gal routes album videos into Pictures on Android; skip album
  /// there so files land under Movies and appear in the gallery app.
  static Future<void> _putVideoToGallery(
    String path, {
    String? albumName,
  }) async {
    if (!kIsWeb && Platform.isAndroid) {
      await Gal.putVideo(path);
      return;
    }
    await Gal.putVideo(path, album: albumName ?? 'IsmChat');
  }

  /// iOS [image_picker] copies each gallery pick to a unique `image_picker_<uuid>`
  /// temp file — same photo, different name every pick.
  static final RegExp _iosImagePickerEphemeralName = RegExp(
    r'^image_picker_.+\.(jpe?g|png|heic|webp|mp4|mov)$',
    caseSensitive: false,
  );

  static final RegExp _contentAddressedPresignName = RegExp(
    r'^img_[a-f0-9]{16}\.[a-z0-9]+$',
    caseSensitive: false,
  );

  /// True when the picker supplied a one-off temp name (not a stable gallery name).
  static bool isEphemeralPickerFileName(String? name) {
    final trimmed = name?.trim() ?? '';
    if (trimmed.isEmpty) return false;
    return _iosImagePickerEphemeralName.hasMatch(trimmed);
  }

  /// Keeps user-facing names (e.g. `vacation.jpg`) after crop; recomputes hash names.
  static bool shouldPreservePresignNameOnGalleryEdit(String? existing) {
    final trimmed = existing?.trim() ?? '';
    if (trimmed.isEmpty) return false;
    if (isEphemeralPickerFileName(trimmed)) return false;
    if (_contentAddressedPresignName.hasMatch(trimmed)) return false;
    return true;
  }

  /// Presign / same-name storage key: prefer [pickerName] (`XFile.name`), not a
  /// temp path or timestamp. See [IsmChatSameNameAttachmentUpload].
  ///
  /// When [fileBytes] is set and the picker name is ephemeral, uses
  /// `img_<sha256-prefix>.<ext>` so the same bytes get the same presign name.
  static String resolveOutboundPresignFileName({
    String? pickerName,
    String? path,
    String? extension,
    Uint8List? fileBytes,
  }) {
    final trimmed = pickerName?.trim() ?? '';
    final pathTrimmed = path?.trim() ?? '';
    final fromPath =
        pathTrimmed.isNotEmpty ? basename(pathTrimmed) : '';
    final effective = trimmed.isNotEmpty ? trimmed : fromPath;
    final ext = _presignExtensionFrom(
      effectiveName: effective,
      fallbackExtension: extension,
    );

    if (fileBytes != null &&
        fileBytes.isNotEmpty &&
        isEphemeralPickerFileName(effective)) {
      return _contentAddressedPresignFileName(fileBytes, ext);
    }

    if (trimmed.isNotEmpty) return trimmed;
    if (fromPath.isNotEmpty) return fromPath;

    final extOnly = extension?.trim().toLowerCase() ?? '';
    return extOnly.isNotEmpty ? 'media_$extOnly' : 'media';
  }

  static String _presignExtensionFrom({
    required String effectiveName,
    String? fallbackExtension,
  }) {
    if (effectiveName.contains('.')) {
      return effectiveName.split('.').last.toLowerCase();
    }
    return fallbackExtension?.trim().toLowerCase() ?? '';
  }

  static String _contentAddressedPresignFileName(
    Uint8List bytes,
    String extension,
  ) {
    final digest = sha256.convert(bytes).toString().substring(0, 16);
    final ext = extension.isNotEmpty ? extension : 'jpg';
    return 'img_$digest.$ext';
  }

  /// Resolves a stable on-disk file name from attachment metadata or URL.
  static String resolveSaveFileName({
    required String fileName,
    required String url,
    String extension = '',
  }) {
    final ext = extension.trim().toLowerCase();
    final generic = ext.isNotEmpty ? 'file.$ext' : 'file';
    final fromUrl = url.isValidUrl ? basename(Uri.parse(url).path) : '';
    // [fileName] is chosen by the sender and is joined to a directory path
    // when saving. Returned as is, `../x` or an absolute path wrote the
    // download over any file the app owns (the chat database included).
    return safeFileName(
      fileName,
      fallback: safeFileName(fromUrl, fallback: generic),
    );
  }

  /// Guarantees [name] ends with [extension] for gallery save APIs.
  static String ensureFileExtension(String name, String extension) {
    final normalizedExt =
        extension.startsWith('.') ? extension.substring(1) : extension;
    if (normalizedExt.isEmpty) return name;

    final sanitized = name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_').trim();
    if (sanitized.isEmpty) return 'file.$normalizedExt';

    final lower = sanitized.toLowerCase();
    final dottedExt = '.$normalizedExt'.toLowerCase();
    if (lower.endsWith(dottedExt)) return sanitized;

    final dotIndex = sanitized.lastIndexOf('.');
    if (dotIndex > 0 && dotIndex < sanitized.length - 1) {
      return sanitized;
    }
    return '$sanitized.$normalizedExt';
  }

  /// Saves audio, documents, and other non-gallery files to device storage.
  ///
  /// Network files download to a temp file first (same pattern as gallery media),
  /// then copy to Downloads or app documents. Modern Android does not require
  /// legacy storage permission for app-scoped paths.
  static Future<void> saveFileToDevice({
    required String url,
    required String fileName,
    void Function(int)? downloadProgress,
  }) async {
    if (kIsWeb) {
      if (url.isValidUrl) {
        IsmChatBlob.fileDownloadWithUrl(url);
      } else {
        IsmChatBlob.fileDownloadWithBytes(
          url.strigToUnit8List,
          downloadName: fileName,
        );
      }
      showToast('Save your media');
      return;
    }

    try {
      final resolvedName = resolveSaveFileName(fileName: fileName, url: url);
      late final File sourceFile;

      if (url.isValidUrl) {
        sourceFile = await _downloadUrlToTempFile(
          url: url,
          fileName: resolvedName,
          onProgress: downloadProgress,
        );
      } else {
        sourceFile = File(url);
        if (!await sourceFile.exists()) {
          showToast('Unable to save media');
          return;
        }
      }

      final savedPath = await _copySavedFileToDevice(sourceFile, resolvedName);
      if (savedPath == null) {
        await SharePlus.instance.share(
          ShareParams(files: [XFile(sourceFile.path)]),
        );
        showToast('Save your media');
        return;
      }

      showToast('Saved media successfully');
    } catch (e, st) {
      IsmChatLog.error('saveFileToDevice error: $e', st);
      showToast('Unable to save media');
    }
  }

  static Future<File> _downloadUrlToTempFile({
    required String url,
    required String fileName,
    void Function(int)? onProgress,
  }) async {
    final tempPath = join(Directory.systemTemp.path, fileName);
    final dio = IsmChatMediaHttp.createDio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 30),
        receiveTimeout: const Duration(seconds: 120),
      ),
    );
    final response = await dio.download(
      url,
      tempPath,
      deleteOnError: true,
      onReceiveProgress: (count, total) {
        if (total > 0) {
          onProgress?.call(((count / total) * 100).floor());
        }
      },
    );
    if (response.statusCode != 200) {
      throw Exception('Download failed (${response.statusCode})');
    }

    final file = File(tempPath);
    if (!await file.exists() || await file.length() == 0) {
      throw Exception('Downloaded file is empty');
    }
    return file;
  }

  static Future<String?> _copySavedFileToDevice(
    File sourceFile,
    String fileName,
  ) async {
    final downloadsDir = await getDownloadsDirectory();
    final destinations = <Directory>[
      if (downloadsDir != null) downloadsDir,
      await getApplicationDocumentsDirectory(),
    ];

    for (final directory in destinations) {
      try {
        final destPath = join(directory.path, fileName);
        final copied = await sourceFile.copy(destPath);
        if (await copied.exists() && await copied.length() > 0) {
          return destPath;
        }
      } catch (e, st) {
        IsmChatLog.error(
          'saveFileToDevice copy failed (${directory.path}): $e',
          st,
        );
      }
    }
    return null;
  }

  static Widget buildSusWidget(
    String susTag, {
    bool showTrailingDivider = true,
  }) =>
      Container(
        padding: IsmChatDimens.edgeInsets10_0,
        height: IsmChatDimens.forty,
        width: double.infinity,
        alignment: Alignment.centerLeft,
        child: susTag != '#'
            ? Row(
                mainAxisAlignment: MainAxisAlignment.start,
                children: <Widget>[
                  Text(
                    susTag,
                    textScaler: const TextScaler.linear(1.5),
                    style: IsmChatStyles.w600Black14,
                  ),
                  if (showTrailingDivider &&
                      !IsmChatResponsive.isWeb(
                          IsmChatConfig.kNavigatorKey.currentContext ??
                              IsmChatConfig.context))
                    SizedBox(
                        width: IsmChatDimens.percentWidth(.8),
                        child: Divider(
                          height: .0,
                          indent: IsmChatDimens.ten,
                        ))
                ],
              )
            : Text(
                '${IsmChatStrings.inviteToChat} ${IsmChatConfig.communicationConfig.projectConfig.appName}',
                style: IsmChatStyles.w600Black14
                    .copyWith(color: const Color(0xff9E9CAB))),
      );

  static Future<File> convertToJpeg(File file) async {
    var imageBytes = await file.readAsBytes();
    var image = img.decodeImage(imageBytes);
    if (image == null) return file;
    List<int> jpegBytes = img.encodeJpg(image);
    final savedFile = File(
        await getSavePath('${DateTime.now().millisecondsSinceEpoch}.jpeg'));
    await savedFile.writeAsBytes(jpegBytes);
    return savedFile;
    // try {
    //   final decodedWebP = await img.decodeImageFile(file.absolute.path);
    //   if (decodedWebP == null) {
    //     throw Exception('Unable to Decode File');
    //   }
    //   final encodeJpeg = img.encodeJpg(decodedWebP);
    //   final savedFile = File(
    //       await getSavePath('${DateTime.now().millisecondsSinceEpoch}.jpeg'));
    //   await savedFile.writeAsBytes(encodeJpeg);
    //   return savedFile;
    // } catch (e) {
    //   return file;
    // }
  }

  static Future<String> getSavePath(String filename) async {
    final directory = await getTemporaryDirectory();
    return '${directory.path}/$filename';
  }

  static IsmChatConversationsController get conversationController =>
      Get.find<IsmChatConversationsController>(tag: IsmChat.i.chatListPageTag);

  static bool get conversationControllerRegistered =>
      Get.isRegistered<IsmChatConversationsController>(
          tag: IsmChat.i.chatListPageTag);

  static IsmChatPageController get chatPageController =>
      Get.find<IsmChatPageController>(tag: IsmChat.i.chatPageTag);

  static bool get chatPageControllerRegistered =>
      Get.isRegistered<IsmChatPageController>(tag: IsmChat.i.chatPageTag);

  /// Outbound API `body` for attachment messages (image, video, doc, etc.).
  ///
  /// Image/video captions are duplicated in `body` and metadata `captionMessage`.
  /// When there is no caption, use a type-specific placeholder in `body` for
  /// image, video, GIF, and sticker so conversation previews and reply strips
  /// stay readable. Other attachment types without a caption use an empty
  /// `body`. Reuse from send mixins so web and mobile stay aligned.
  static String outboundAttachmentBody(
    String? caption, {
    IsmChatMediaType? mediaType,
  }) {
    final trimmed = caption?.trim() ?? '';
    if (trimmed.isNotEmpty) {
      return trimmed;
    }
    return _outboundAttachmentPlaceholderBody(mediaType);
  }

  /// Whether [body] is only the placeholder sent with attachment-only messages
  /// (no caption). Used by thread panel rendering so "Image" is not shown as text.
  static bool isOutboundAttachmentPlaceholderBody(String body) {
    final trimmed = body.trim();
    if (trimmed.isEmpty) return false;
    return trimmed == IsmChatStrings.image ||
        trimmed == IsmChatStrings.video ||
        trimmed == IsmChatStrings.gif ||
        trimmed == IsmChatStrings.sticker;
  }

  /// Type labels and wire placeholders that must not be sent as captionMessage.
  ///
  /// Reused by multi-photo sends so batch preview text ([multipleMediaBatchLabel],
  /// [AttachmentMessage:Multiple]) does not land in metadata caption.
  static bool isOutboundMediaCaptionPlaceholder(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return false;
    if (isOutboundAttachmentPlaceholderBody(trimmed)) {
      return true;
    }
    if (trimmed == 'AttachmentMessage:Multiple') {
      return true;
    }
    if (trimmed == IsmChatStrings.imagesAndVideos) {
      return true;
    }
    return false;
  }

  /// Wire `body` when an attachment has no caption (see [outboundAttachmentBody]).
  static String _outboundAttachmentPlaceholderBody(
      IsmChatMediaType? mediaType) {
    switch (mediaType) {
      case IsmChatMediaType.image:
        return IsmChatStrings.image;
      case IsmChatMediaType.video:
        return IsmChatStrings.video;
      case IsmChatMediaType.gif:
        return IsmChatStrings.gif;
      case IsmChatMediaType.sticker:
        return IsmChatStrings.sticker;
      default:
        return '';
    }
  }

  /// Metadata `caption` / `captionMessage` for outbound attachment sends.
  static String? outboundAttachmentCaptionMeta(String? caption) {
    final trimmed = caption?.trim() ?? '';
    if (trimmed.isEmpty || isOutboundMediaCaptionPlaceholder(trimmed)) {
      return null;
    }
    return trimmed;
  }

  /// FCM / conversation preview for a multi photo+video batch (no docs).
  static String multipleMediaBatchLabel({
    required bool hasVideo,
    required bool hasImage,
  }) {
    if (hasVideo && hasImage) {
      return IsmChatStrings.imagesAndVideos;
    }
    if (hasVideo) {
      return IsmChatStrings.video;
    }
    return IsmChatStrings.image;
  }

  static String multipleMediaBatchLabelFromAttachments(
    Iterable<AttachmentModel> attachments,
  ) {
    var hasVideo = false;
    var hasImage = false;
    for (final attachment in attachments) {
      if (!attachment.isGridMediaAttachment) {
        continue;
      }
      if (attachment.resolvedMediaType == IsmChatMediaType.video) {
        hasVideo = true;
      } else {
        hasImage = true;
      }
      if (hasVideo && hasImage) {
        break;
      }
    }
    return multipleMediaBatchLabel(hasVideo: hasVideo, hasImage: hasImage);
  }

  static String multipleMediaBatchLabelFromWebMedia(
    Iterable<WebMediaModel> mediaList,
  ) {
    var hasVideo = false;
    var hasImage = false;
    for (final media in mediaList) {
      if (media.isVideo) {
        hasVideo = true;
      } else {
        hasImage = true;
      }
      if (hasVideo && hasImage) {
        break;
      }
    }
    return multipleMediaBatchLabel(hasVideo: hasVideo, hasImage: hasImage);
  }

  /// Conversation list subtitle for [multipleAttachments] (caption or media label).
  static String resolveMultipleAttachmentsPreviewLabel({
    required String body,
    IsmChatMetaData? metaData,
    List<AttachmentModel>? attachments,
  }) {
    const placeholder = 'AttachmentMessage:Multiple';
    final trimmed = body.trim();
    if (trimmed.isNotEmpty && trimmed != placeholder) {
      return trimmed;
    }
    final metaLabel = metaData
        ?.customMetaData?[IsmChatConstants.multipleMediaPreviewLabelKey];
    if (metaLabel is String && metaLabel.trim().isNotEmpty) {
      return metaLabel.trim();
    }
    if (attachments != null && attachments.isNotEmpty) {
      return multipleMediaBatchLabelFromAttachments(attachments);
    }
    return IsmChatStrings.image;
  }

  static String lastMessageBodyForConversationSync(
      IsmChatMessageModel message) {
    if (message.customType != IsmChatCustomMessageType.multipleAttachments) {
      return message.body;
    }
    return resolveMultipleAttachmentsPreviewLabel(
      body: message.body,
      metaData: message.metaData,
      attachments: message.attachments,
    );
  }

  static Map<String, dynamic>? mergeMultipleMediaPreviewMeta({
    Map<String, dynamic>? existing,
    required String previewLabel,
  }) {
    return {
      ...?existing,
      IsmChatConstants.multipleMediaPreviewLabelKey: previewLabel,
    };
  }

  /// Picks the first non-empty per-file caption, else composer text.
  ///
  /// Skips localized type labels and batch preview strings so they are not
  /// duplicated into captionMessage on multi-media sends.
  static String resolveOutboundMediaCaption({
    String? mediaCaption,
    String? composerText,
  }) {
    final fromMedia = mediaCaption?.trim() ?? '';
    if (fromMedia.isNotEmpty && !isOutboundMediaCaptionPlaceholder(fromMedia)) {
      return fromMedia;
    }
    final fromComposer = composerText?.trim() ?? '';
    if (fromComposer.isNotEmpty &&
        !isOutboundMediaCaptionPlaceholder(fromComposer)) {
      return fromComposer;
    }
    return '';
  }

  static bool isOnlyEmoji(String text) {
    final emojiRegex = RegExp(
      r'^('
      r'[\u{1F600}-\u{1F64F}]|' // Emoticons
      r'[\u{1F300}-\u{1F5FF}]|' // Symbols & Pictographs
      r'[\u{1F680}-\u{1F6FF}]|' // Transport & Map
      r'[\u{2600}-\u{26FF}]|' // Misc symbols
      r'[\u{2700}-\u{27BF}]|' // Dingbats
      r'[\u{1F1E6}-\u{1F1FF}]|' // Flags
      r'[\u{1F900}-\u{1F9FF}]|' // Supplemental symbols
      r'[\u{1FA70}-\u{1FAFF}]|' // Extended pictographs
      r'[\u{200D}]|' // Zero width joiner
      r'[\u{FE0F}]' // Emoji variation selector
      r')+$',
      unicode: true,
    );
    return emojiRegex.hasMatch(text);
  }
}
