part of '../chat_page_controller.dart';
// coverage:ignore-start
// Camera plugin (availableCameras / takePicture) has no VM implementation.

/// Error codes the camera plugins (iOS, Android CameraX, web) raise when the
/// user has refused camera access.
const _kCameraPermissionErrors = {
  'CameraAccessDenied',
  'CameraAccessDeniedWithoutPrompt',
  'CameraAccessRestricted',
  'cameraPermission',
};

/// Error codes raised when the user has refused microphone access.
const _kAudioPermissionErrors = {
  'AudioAccessDenied',
  'AudioAccessDeniedWithoutPrompt',
  'AudioAccessRestricted',
};

/// Mirrors a front-camera JPEG in place. Top-level so it can run in
/// [compute]: decoding a full-resolution photo on the UI isolate froze the
/// app for about a second after every selfie.
Future<String?> _ismMirrorJpeg(String path) async {
  final file = File(path);
  final image = img.decodeImage(await file.readAsBytes());
  if (image == null) return null;
  await file.writeAsBytes(
    img.encodeJpg(img.flipHorizontal(image)),
    flush: true,
  );
  return path;
}

/// Camera operations mixin for IsmChatPageController.
///
/// [openCamera] shows the camera screen; the screen itself starts and stops
/// the hardware ([initializeCamera] / [disposeCamera]), so it appears at once
/// with a loader instead of after the camera is ready.
mixin IsmChatPageCameraOperationsMixin on GetxController {
  /// Gets the controller instance.
  IsmChatPageController get _controller => this as IsmChatPageController;

  bool get _isWebLayout => IsmChatResponsive.isWeb(
    IsmChatConfig.kNavigatorKey.currentContext ?? IsmChatConfig.context,
  );

  /// Whether the camera screen is open or opening.
  bool get isCameraOpen => _controller._isCameraOpen;

  /// Opens the camera screen (mobile) or the inline camera (web).
  ///
  /// Taps while the camera is already open or opening are ignored.
  Future<void> openCamera() async {
    if (_controller._isCameraOpen) return;
    _controller._isCameraOpen = true;
    if (_isWebLayout) {
      // Cleared by [onCameraViewClosed] when the inline view goes away.
      _controller.isCameraView = true;
      return;
    }
    try {
      await IsmChatRoute.goToRoute(const IsmChatCameraView());
    } finally {
      _controller._isCameraOpen = false;
    }
  }

  /// Called by [IsmChatCameraView] when it appears: [view] becomes the
  /// camera's owner and the camera starts.
  Future<bool> attachCameraView(Object view) {
    _controller._cameraOwner = view;
    return _startCamera();
  }

  /// Whether [view] is the camera screen currently owning the camera.
  bool isCameraOwner(Object view) => identical(_controller._cameraOwner, view);

  /// Called by [IsmChatCameraView] when it is removed. A screen that is
  /// still animating out after a newer one opened is no longer the owner
  /// and must not stop that newer screen's camera.
  Future<void> onCameraViewClosed(Object view) async {
    if (!isCameraOwner(view)) return;
    _controller
      .._cameraOwner = null
      .._isCameraOpen = false
      .._isSwitchingCamera = false;
    await disposeCamera();
  }

  /// Starts the camera with the selected lens (front on first use).
  ///
  /// Returns false when the camera could not start; the user has then been
  /// told why and the camera screen closed.
  Future<bool> initializeCamera() => _startCamera();

  /// Releases the camera hardware. Safe to call more than once.
  Future<void> disposeCamera() async {
    _controller._cameraGeneration++;
    await _releaseCamera();
  }

  /// Switches between the front and back camera.
  Future<bool> toggleCamera() async {
    if (_isWebLayout ||
        _controller._isSwitchingCamera ||
        _controller.isRecording) {
      return false;
    }
    final next = _controller.isFrontCameraSelected
        ? CameraLensDirection.back
        : CameraLensDirection.front;
    final cameras = _controller._cameras;
    if (cameras.isNotEmpty && !cameras.any((c) => c.lensDirection == next)) {
      return false;
    }
    _controller._isSwitchingCamera = true;
    try {
      _controller.isFrontCameraSelected = !_controller.isFrontCameraSelected;
      return await _startCamera();
    } finally {
      _controller._isSwitchingCamera = false;
    }
  }

  /// Checks camera permission status (web: browser permission state).
  Future<bool> checkCameraPermission() async {
    if (_isWebLayout && kIsWeb) {
      return await IsmChatBlob.checkPermission('camera') == 'granted';
    }
    return Permission.camera.isGranted;
  }

  Future<bool> _startCamera({bool retry = true}) async {
    final generation = ++_controller._cameraGeneration;
    // The previous camera must be released before another is opened:
    // Android refuses a second open while the first is held.
    await _releaseCamera();
    if (generation != _controller._cameraGeneration) return false;

    CameraController? camera;
    try {
      if (_controller._cameras.isEmpty) {
        _controller._cameras = await availableCameras();
        if (generation != _controller._cameraGeneration) return false;
      }
      final cameras = _controller._cameras;
      if (cameras.isEmpty) {
        await _failCamera(generation, IsmChatStrings.cameraOpenFailed);
        return false;
      }
      final direction = _controller.isFrontCameraSelected
          ? CameraLensDirection.front
          : CameraLensDirection.back;
      // Pick by lens direction: indexing threw on single-camera devices and
      // the list order is not guaranteed.
      final description =
          cameras.where((c) => c.lensDirection == direction).firstOrNull ??
          cameras.first;
      camera = CameraController(
        description,
        ResolutionPreset.high,
        enableAudio: !_controller._cameraAudioDenied,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );
      _controller._cameraController = camera;
      await camera.initialize();

      if (generation != _controller._cameraGeneration) {
        // Closed or switched while starting.
        if (identical(_controller._cameraController, camera)) {
          _controller._cameraController = null;
        }
        await _disposeCameraQuietly(camera);
        return false;
      }
      if (!kIsWeb) {
        try {
          await camera.setFlashMode(_controller.flashMode);
        } catch (_) {
          // Front lenses often have no flash.
        }
      }
      _controller.areCamerasInitialized = camera.value.isInitialized;
      return camera.value.isInitialized;
    } on CameraException catch (e) {
      IsmChatLog.error('Camera start failed ${e.code}: ${e.description}');
      await _discardFailedCamera(camera);
      if (generation != _controller._cameraGeneration) return false;

      if (_kAudioPermissionErrors.contains(e.code) &&
          !_controller._cameraAudioDenied) {
        // Photos do not need the microphone: open without sound.
        _controller._cameraAudioDenied = true;
        unawaited(_showPermissionDialog(audio: true));
        return _startCamera(retry: retry);
      }
      if (_kCameraPermissionErrors.contains(e.code)) {
        final openedSettings = await _showPermissionDialog(audio: false);
        // From Settings the app resumes on the camera screen, which then
        // restarts the camera; otherwise close the screen.
        if (!openedSettings && generation == _controller._cameraGeneration) {
          _closeCameraScreen();
        }
        return false;
      }
      return _retryOrFail(generation, retry);
    } catch (e, st) {
      IsmChatLog.error('Camera start failed: $e', st);
      await _discardFailedCamera(camera);
      if (generation != _controller._cameraGeneration) return false;
      return _retryOrFail(generation, retry);
    }
  }

  /// Disposes a controller whose start failed. Only that controller: a
  /// newer start may already own [IsmChatPageController.activeCameraController].
  Future<void> _discardFailedCamera(CameraController? camera) async {
    if (camera == null) return;
    if (identical(_controller._cameraController, camera)) {
      _controller._cameraController = null;
      _controller.areCamerasInitialized = false;
    }
    await _disposeCameraQuietly(camera);
  }

  /// One retry covers the camera still being released by another screen
  /// or app; after that the user is told and the screen closes.
  Future<bool> _retryOrFail(int generation, bool retry) async {
    if (retry) {
      await Future<void>.delayed(const Duration(milliseconds: 400));
      if (generation != _controller._cameraGeneration) return false;
      return _startCamera(retry: false);
    }
    await _failCamera(generation, IsmChatStrings.cameraOpenFailed);
    return false;
  }

  Future<void> _failCamera(int generation, String message) async {
    if (generation != _controller._cameraGeneration) return;
    IsmChatUtility.showToast(message, timeOutInSec: 2);
    _closeCameraScreen();
  }

  void _closeCameraScreen() {
    if (_isWebLayout) {
      _controller.isCameraView = false;
      return;
    }
    if (_controller._cameraOwner != null) IsmChatRoute.goBack();
  }

  /// Explains a refused permission and offers Settings. Settings is only
  /// opened when the user picks it, never automatically. Returns whether
  /// the user picked it.
  Future<bool> _showPermissionDialog({required bool audio}) async {
    if (_controller._isCameraDialogOpen) return false;
    _controller._isCameraDialogOpen = true;
    var openedSettings = false;
    try {
      final isWeb = _isWebLayout && kIsWeb;
      await IsmChatContextWidget.showDialogContext(
        content: IsmChatAlertDialogBox(
          title: audio
              ? IsmChatStrings.micePermissionBlock
              : IsmChatStrings.cameraPermissionBlock,
          body: switch ((audio, isWeb)) {
            (true, true) => IsmChatStrings.micePermissionBlockBody,
            (true, false) => IsmChatStrings.micePermissionSettingsBody,
            (false, true) => IsmChatStrings.cameraPermissionBlockBody,
            (false, false) => IsmChatStrings.cameraPermissionSettingsBody,
          },
          tone: IsmChatDialogTone.warning,
          icon: audio ? Icons.mic_off_outlined : Icons.no_photography_outlined,
          cancelLabel: isWeb ? IsmChatStrings.okay : IsmChatStrings.cancel,
          actionLabels: isWeb ? null : [IsmChatStrings.openSettings],
          callbackActions: isWeb
              ? null
              : [
                  () {
                    openedSettings = true;
                    unawaited(AppSettings.openAppSettings());
                  },
                ],
        ),
      );
    } finally {
      _controller._isCameraDialogOpen = false;
    }
    return openedSettings;
  }

  Future<void> _releaseCamera() async {
    _controller.areCamerasInitialized = false;
    final camera = _controller._cameraController;
    if (camera == null) return;
    _controller._cameraController = null;
    await _disposeCameraQuietly(camera);
  }

  Future<void> _disposeCameraQuietly(CameraController camera) async {
    try {
      await camera.dispose();
    } catch (e, st) {
      // Disposal race with the camera plugin; nothing to recover.
      IsmChatLog.info('Camera dispose failed: $e');
      IsmChatSdkEvents.internal(
        'camera_dispose_failed',
        isError: false,
        error: e,
        stackTrace: st,
      );
    }
  }

  /// Toggles the camera flash mode.
  void toggleFlash([FlashMode? mode]) {
    if (mode != null) {
      _controller.flashMode = mode;
    } else {
      if (_controller.flashMode == FlashMode.off) {
        _controller.flashMode = FlashMode.always;
      } else if (_controller.flashMode == FlashMode.always) {
        _controller.flashMode = FlashMode.auto;
      } else if (_controller.flashMode == FlashMode.auto) {
        _controller.flashMode = FlashMode.off;
      } else {
        _controller.flashMode = FlashMode.torch;
      }
    }
    final camera = _controller._cameraController;
    if (camera == null || !camera.value.isInitialized) return;
    camera.setFlashMode(_controller.flashMode).catchError((Object e) {
      IsmChatLog.info('setFlashMode failed: $e');
    });
  }

  /// Takes a photo using the camera.
  void takePhoto() async {
    final camera = _controller._cameraController;
    if (camera == null ||
        !camera.value.isInitialized ||
        _controller._isCapturingPhoto) {
      return;
    }
    final generation = _controller._cameraGeneration;
    final isFront =
        camera.description.lensDirection == CameraLensDirection.front;
    _controller._isCapturingPhoto = true;
    final XFile file;
    try {
      file = await camera.takePicture();
    } catch (e, st) {
      // Camera not ready / already capturing / disposed.
      IsmChatLog.error('takePicture failed: $e', st);
      return;
    } finally {
      _controller._isCapturingPhoto = false;
    }
    // The screen was closed while capturing: popping now would close the
    // chat instead.
    if (generation != _controller._cameraGeneration) return;

    final isMobile = IsmChatResponsive.isMobile(
      IsmChatConfig.kNavigatorKey.currentContext ?? IsmChatConfig.context,
    );
    if (isMobile) IsmChatRoute.goBack();

    var mainFile = file;
    if (isFront && !kIsWeb) {
      try {
        final mirrored = await compute(_ismMirrorJpeg, file.path);
        if (mirrored != null) mainFile = XFile(mirrored);
      } catch (e, st) {
        IsmChatLog.error('Mirroring front photo failed: $e', st);
      }
    }

    await _controller.updateImage(mainFile);
    if (isMobile) {
      await IsmChatRoute.goToRoute(const IsmChatImageEditView());
    }
  }
}
// coverage:ignore-end
