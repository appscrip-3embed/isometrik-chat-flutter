import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/utilities/blob_io.dart'
    if (dart.library.html) 'package:isometrik_chat_flutter/src/utilities/blob_html.dart';

class IsmChatCameraView extends StatefulWidget {
  const IsmChatCameraView({super.key});

  @override
  State<IsmChatCameraView> createState() => _CameraScreenViewState();
}

class _CameraScreenViewState extends State<IsmChatCameraView>
    with WidgetsBindingObserver {
  final controller = IsmChatUtility.chatPageController;

  /// The camera was released because the app went to the background.
  bool _stoppedForBackground = false;

  /// The recorded-video preview is on top; the camera stays off until it
  /// closes.
  bool _isShowingVideo = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // The screen shows a loader while the camera starts.
    unawaited(controller.attachCameraView(this));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!controller.isCameraOwner(this)) return;
    switch (state) {
      // Only `paused` (really backgrounded): `inactive` also fires for the
      // system permission prompt, and stopping then would restart the camera
      // right after the user answers.
      case AppLifecycleState.paused:
        _stoppedForBackground = true;
        if (controller.isRecording) {
          controller
            ..isRecording = false
            ..forRecordTimer?.cancel()
            ..myDuration = const Duration();
        }
        _setRecordHeld(false);
        _restoreFlashAfterVideo();
        unawaited(controller.disposeCamera());
      case AppLifecycleState.resumed:
        if (!_stoppedForBackground) return;
        _stoppedForBackground = false;
        if (!_isShowingVideo) unawaited(controller.initializeCamera());
      default:
        break;
    }
  }


  /// Held down on the capture button for a video: the button turns red at
  /// once, before the plugin has finished starting the recording (up to a
  /// second on Android, where CameraX rebinds its use cases first).
  final _recordHeld = ValueNotifier<bool>(false);

  /// Recording calls can finish after the screen closed and disposed
  /// [_recordHeld].
  void _setRecordHeld(bool value) {
    if (mounted) _recordHeld.value = value;
  }

  /// `startVideoRecording` has been called and has not returned yet.
  bool _isStartingRecording = false;

  /// The button was released while the recording was still starting.
  bool _stopWhenStarted = false;

  /// The flash mode to restore after a video turned on the torch.
  FlashMode? _flashBeforeVideo;

  /// The camera already prepared for recording (see [_prepareForVideo]).
  CameraController? _preparedCamera;

  /// iOS adds the microphone to the capture session at the first recording,
  /// switching the audio session on the main thread: the preview stalls
  /// just as the video starts. Doing it on finger down moves that work into
  /// the long-press delay. A no-op on Android and web. Not done when the
  /// camera opens, so other apps' audio is only interrupted when the user
  /// is about to capture.
  void _prepareForVideo() {
    if (kIsWeb) return;
    final camera = controller.activeCameraController;
    if (camera == null ||
        !camera.value.isInitialized ||
        identical(camera, _preparedCamera)) {
      return;
    }
    _preparedCamera = camera;
    camera.prepareForVideoRecording().catchError((Object e) {
      IsmChatLog.info('prepareForVideoRecording failed: $e');
    });
  }

  Future<void> _deleteQuietly(String path) async {
    try {
      await File(path).delete();
    } catch (_) {
      // Temp file; the OS clears it eventually.
    }
  }

  void _restoreFlashAfterVideo() {
    final previous = _flashBeforeVideo;
    _flashBeforeVideo = null;
    if (previous != null) controller.toggleFlash(previous);
  }

  Future<void> _startVideo() async {
    if (controller.isRecording || _isStartingRecording) return;
    final camera = controller.activeCameraController;
    if (camera == null || !camera.value.isInitialized) return;
    _isStartingRecording = true;
    _stopWhenStarted = false;
    _setRecordHeld(true);

    if ([FlashMode.always, FlashMode.auto].contains(controller.flashMode)) {
      _flashBeforeVideo = controller.flashMode;
      controller.toggleFlash(FlashMode.torch);
    }
    // Throws when mic permission is denied or the camera is busy.
    try {
      await camera.startVideoRecording();
    } catch (e, st) {
      IsmChatLog.error('startVideoRecording failed: $e', st);
      _isStartingRecording = false;
      _setRecordHeld(false);
      _restoreFlashAfterVideo();
      return;
    }
    _isStartingRecording = false;

    // The camera was released (app backgrounded, screen closed) while
    // starting: its recording went with it.
    if (!mounted || !identical(controller.activeCameraController, camera)) {
      _setRecordHeld(false);
      _flashBeforeVideo = null;
      return;
    }
    if (_stopWhenStarted) {
      // Released before the recording had started: nothing worth sending.
      try {
        final file = await camera.stopVideoRecording();
        if (!kIsWeb) await _deleteQuietly(file.path);
      } catch (e, st) {
        IsmChatLog.error('stopVideoRecording failed: $e', st);
      }
      _setRecordHeld(false);
      _restoreFlashAfterVideo();
      return;
    }
    controller
      ..startTimer()
      ..isRecording = true;
  }

  Widget _buildCaptureButton({
    required IsmChatPageController controller,
    required bool isMobile,
  }) =>
      GestureDetector(
        onLongPressDown: (_) => _prepareForVideo(),
        onLongPressStart: (_) => _startVideo(),
        onLongPressCancel: () {
          if (_isStartingRecording) _stopWhenStarted = true;
        },
        onLongPressEnd: (_) async {
          if (_isStartingRecording) {
            _stopWhenStarted = true;
            return;
          }
          if (!controller.isRecording) return;
          final camera = controller.activeCameraController;
          XFile file;
          try {
            if (camera == null) throw StateError('camera released');
            file = await camera.stopVideoRecording();
          } catch (e, st) {
            IsmChatLog.error('stopVideoRecording failed: $e', st);
            controller
              ..isRecording = false
              ..forRecordTimer?.cancel();
            _setRecordHeld(false);
            _restoreFlashAfterVideo();
            return;
          }
          controller
            ..isRecording = false
            ..forRecordTimer?.cancel()
            ..myDuration = const Duration();
          _setRecordHeld(false);
          _restoreFlashAfterVideo();
          if (!mounted) return;

          if (kIsWeb) {
            var bytes = await file.readAsBytes();
            var fileSize = IsmChatUtility.formatBytes(
              int.parse(
                bytes.length.toString(),
              ),
            );
            var thumbnailBytes =
                await IsmChatBlob.getVideoThumbnailBytesWithPackage(
              bytes,
            );
            controller.webMedia.add(
              WebMediaModel(
                dataSize: fileSize,
                isVideo: true,
                platformFile: IsmchPlatformFile(
                  name: '${DateTime.now().millisecondsSinceEpoch}.mp4',
                  bytes: bytes,
                  path: file.path,
                  size: bytes.length,
                  extension: 'mp4',
                  thumbnailBytes: thumbnailBytes,
                ),
              ),
            );
          } else {
            // Release the camera while the video plays, then reopen the same
            // lens if the user comes back to record again.
            _isShowingVideo = true;
            await controller.disposeCamera();
            await IsmChatRoute.goToRoute(IsmChatVideoView(
              file: file,
            ));
            _isShowingVideo = false;
            if (mounted && controller.isCameraOwner(this)) {
              _stoppedForBackground = false;
              unawaited(controller.initializeCamera());
            }
          }
        },
        onTap: controller.isRecording ? null : controller.takePhoto,
        child: ValueListenableBuilder<bool>(
          valueListenable: _recordHeld,
          builder: (_, held, _) {
            final recording = held || controller.isRecording;
            return isMobile
                ? Container(
                    height: IsmChatDimens.seventy,
                    width: IsmChatDimens.seventy,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: IsmChatColors.whiteColor,
                        width: IsmChatDimens.three,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Container(
                      height: IsmChatDimens.fifty,
                      width: IsmChatDimens.fifty,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: recording
                            ? Colors.red
                            : IsmChatColors.whiteColor,
                      ),
                    ),
                  )
                : Container(
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: IsmChatColors.whiteColor,
                        width: IsmChatDimens.two,
                      ),
                      shape: BoxShape.circle,
                      color: recording
                          ? Colors.red
                          : IsmChatConfig.chatTheme.primaryColor,
                    ),
                    height: IsmChatDimens.sixty,
                    width: IsmChatDimens.sixty,
                  );
          },
        ),
      );

  Widget _buildBottomControls(
    BuildContext context,
    IsmChatPageController controller,
  ) {
    final isMobile = !IsmChatResponsive.isWeb(context);

    return Container(
      width: IsmChatDimens.percentWidth(1),
      color: isMobile ? IsmChatColors.blackColor : Colors.transparent,
      padding: isMobile
          ? IsmChatDimens.edgeInsets20_0.copyWith(
              top: IsmChatDimens.sixteen,
              bottom: MediaQuery.paddingOf(context).bottom + IsmChatDimens.ten,
            )
          : IsmChatDimens.edgeInsets20_0,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: isMobile
                ? MainAxisAlignment.spaceBetween
                : MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (isMobile)
                IconButton(
                  icon: Icon(
                    controller.flashMode.icon,
                    color: IsmChatColors.whiteColor,
                  ),
                  onPressed: controller.toggleFlash,
                ),
              _buildCaptureButton(
                controller: controller,
                isMobile: isMobile,
              ),
              if (isMobile)
                IconButton(
                  icon: const Icon(
                    Icons.flip_camera_ios,
                    color: Colors.white,
                  ),
                  onPressed: controller.toggleCamera,
                ),
            ],
          ),
          IsmChatDimens.boxHeight10,
          Text(
            IsmChatStrings.cameraHint,
            style: IsmChatStyles.w500White14,
          ),
          if (!isMobile) IsmChatDimens.boxHeight10,
        ],
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _recordHeld.dispose();
    unawaited(controller.onCameraViewClosed(this));
    super.dispose();
  }

  /// Camera preview, or a loader while the camera starts or switches lens.
  Widget _buildPreview() => Obx(() {
    final camera = controller.activeCameraController;
    if (!controller.areCamerasInitialized ||
        camera == null ||
        !camera.value.isInitialized) {
      return const IsmChatLoadingDialog();
    }
    return CameraPreview(camera);
  });

  /// Recording timer badge; rebuilds on each tick without the preview.
  Widget _buildRecordingTimer() => Align(
    alignment: Alignment.topCenter,
    child: Container(
      height: IsmChatDimens.thirty,
      width: IsmChatDimens.eighty,
      margin: IsmChatDimens.edgeInsetsTop20.copyWith(top: 40),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: IsmChatColors.greenColor,
        borderRadius: BorderRadius.circular(IsmChatDimens.five),
      ),
      child: Text(
        controller.myDuration.formatDuration,
        style: const TextStyle(color: IsmChatColors.whiteColor),
      ),
    ),
  );

  Widget _buildCloseButton(VoidCallback onPressed) => Align(
    alignment: Alignment.topLeft,
    child: Padding(
      padding: IsmChatDimens.edgeInsetsTop20.copyWith(top: 40),
      child: IconButton(
        onPressed: onPressed,
        icon: const Icon(Icons.close_rounded, color: IsmChatColors.whiteColor),
      ),
    ),
  );

  /// Timer while recording, close button otherwise.
  Widget _buildTopOverlay(VoidCallback onClose) => Obx(
    () => controller.isRecording
        ? _buildRecordingTimer()
        : _buildCloseButton(onClose),
  );

  @override
  Widget build(BuildContext context) {
    final isWeb = IsmChatResponsive.isWeb(context);
    return MediaQuery.removePadding(
      removeTop: true,
      context: context,
      child: Scaffold(
        extendBodyBehindAppBar: true,
        appBar: PreferredSize(
          preferredSize: Size(
            IsmChatDimens.percentWidth(1),
            IsmChatDimens.zero,
          ),
          child: AppBar(
            systemOverlayStyle: const SystemUiOverlayStyle(
              statusBarIconBrightness: Brightness.light,
              statusBarColor: IsmChatColors.blackColor,
              statusBarBrightness: Brightness.light,
            ),
            backgroundColor: IsmChatColors.blackColor,
            elevation: 0,
          ),
        ),
        backgroundColor: IsmChatColors.blackColor,
        body: isWeb
            ? Stack(
                alignment: Alignment.center,
                children: [
                  _buildPreview(),
                  _buildTopOverlay(() {
                    // Removing the inline view releases the camera.
                    controller.isCameraView = false;
                  }),
                  Positioned(
                    bottom: 0,
                    child: Obx(() => _buildBottomControls(context, controller)),
                  ),
                ],
              )
            : Column(
                children: [
                  Expanded(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        _buildPreview(),
                        _buildTopOverlay(IsmChatRoute.goBack),
                      ],
                    ),
                  ),
                  Obx(() => _buildBottomControls(context, controller)),
                ],
              ),
      ),
    );
  }
}
