import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

class VoiceMessage extends StatefulWidget {
  const VoiceMessage({
    super.key,
    required this.me,
    required this.noise,
    this.audioSrc,
    this.duration,
    this.noiseCount = 27,
    this.meBgColor = Colors.green,
    this.opponentBgColor = Colors.white,
    this.contactFgColor = Colors.grey,
    this.contactCircleColor = Colors.red,
    this.mePlayIconColor = Colors.black,
    this.contactPlayIconColor = Colors.black26,
    this.contactPlayIconBgColor = Colors.grey,
    this.meFgColor = Colors.white,
    this.meProgressOverlayColor,
    this.opponentProgressOverlayColor,
    this.playIcon,
    this.pauseIcon,
    this.loadingIcon,
  });

  final String? audioSrc;

  final Duration? duration;

  final int noiseCount;
  final Color meBgColor,
      meFgColor,
      opponentBgColor,
      contactFgColor,
      contactCircleColor,
      mePlayIconColor,
      contactPlayIconColor,
      contactPlayIconBgColor;
  final bool me;
  final Widget noise;

  /// Optional override for the moving progress overlay color.
  ///
  /// If null, overlay color is derived from bg colors with opacity.
  final Color? meProgressOverlayColor;
  final Color? opponentProgressOverlayColor;

  /// Optional icon widgets for the default circular play/pause button.
  ///
  /// If null, SDK uses default Material icons/spinner.
  final Widget? playIcon;
  final Widget? pauseIcon;
  final Widget? loadingIcon;

  @override
  VoiceMessageState createState() => VoiceMessageState();
}

class VoiceMessageState extends State<VoiceMessage>
    with SingleTickerProviderStateMixin, AutomaticKeepAliveClientMixin {
  /// Keeps the chat row alive while audio plays, so scrolling it out of
  /// view does not stop playback.
  @override
  bool get wantKeepAlive => isPlaying;

  /// The bubble currently playing. Starting another one pauses it, so two
  /// voice notes never play over each other.
  static VoiceMessageState? _playing;

  // Created on first play, not per row: every audio bubble used to open a
  // native player as soon as it was built.
  AudioPlayer? _player;
  StreamSubscription<PlayerState>? _stateSubscription;
  StreamSubscription<Duration>? _positionSubscription;
  StreamSubscription<Duration>? _durationSubscription;
  final double maxNoiseHeight = 60, noiseWidth = 120;
  Duration? _audioDuration;

  final RxBool _isPlaying = false.obs;
  bool get isPlaying => _isPlaying.value;
  set isPlaying(bool value) {
    if (_isPlaying.value == value) return;
    _isPlaying.value = value;
    if (mounted) updateKeepAlive();
  }

  final RxString _remainingTime = ''.obs;
  String get remainingTime => _remainingTime.value;
  set remainingTime(String value) => _remainingTime.value = value;

  final RxBool _audioConfigurationDone = false.obs;
  bool get audioConfigurationDone => _audioConfigurationDone.value;
  set audioConfigurationDone(bool value) =>
      _audioConfigurationDone.value = value;

  AnimationController? _animationController;

  @override
  void initState() {
    super.initState();
    _setDuration();
  }

  AudioPlayer _ensurePlayer() {
    final existing = _player;
    if (existing != null) return existing;
    final player = AudioPlayer();
    _player = player;
    _stateSubscription = player.onPlayerStateChanged.listen((event) {
      switch (event) {
        case PlayerState.stopped:
          break;
        case PlayerState.playing:
          isPlaying = true;
          break;
        case PlayerState.paused:
          isPlaying = false;
          break;
        case PlayerState.completed:
          remainingTime = _audioDuration?.formatDuration ?? '';
          isPlaying = false;
          break;
        default:
          break;
      }
    });
    _positionSubscription = player.onPositionChanged.listen(
      (Duration duration) {
        if (isPlaying) {
          remainingTime = duration.formatDuration;
        }
      },
    );
    // Length unknown before playing (no metadata and the probe failed, e.g.
    // offline): take it from the player so progress can still run.
    _durationSubscription = player.onDurationChanged.listen((duration) {
      final known = _audioDuration;
      if (duration <= Duration.zero ||
          (known != null && known > Duration.zero)) {
        return;
      }
      _audioDuration = duration;
      final animation = _animationController;
      if (animation == null) return;
      animation.duration = duration;
      if (isPlaying && !animation.isAnimating) {
        unawaited(animation.forward());
      }
    });
    return player;
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Container(
        alignment: Alignment.center,
        width: IsmChatDimens.twoHundred,
        height: IsmChatDimens.seventy,
        decoration: BoxDecoration(
          color: widget.me ? widget.meBgColor : widget.opponentBgColor,
          borderRadius: widget.me
              ? IsmChatConfig.chatTheme.chatPageTheme?.selfMessageTheme
                      ?.borderRadius ??
                  BorderRadius.circular(IsmChatDimens.twelve).copyWith(
                    bottomRight: Radius.circular(IsmChatDimens.four),
                  )
              : IsmChatConfig.chatTheme.chatPageTheme?.opponentMessageTheme
                      ?.borderRadius ??
                  BorderRadius.circular(IsmChatDimens.twelve).copyWith(
                    topLeft: Radius.circular(IsmChatDimens.four),
                  ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IsmChatTapHandler(
              onTap: () {
                if (audioConfigurationDone) {
                  _changePlayingStatus();
                }
              },
              child: Obx(() {
                final buttonSize = IsmChatResponsive.isMobile(context)
                    ? IsmChatDimens.forty
                    : IsmChatDimens.fifty;
                final hasCustomIcons = widget.playIcon != null ||
                    widget.pauseIcon != null ||
                    widget.loadingIcon != null;

                if (!audioConfigurationDone) {
                  final loading = widget.loadingIcon ??
                      Container(
                        padding: IsmChatDimens.edgeInsets8,
                        width: IsmChatDimens.ten,
                        child: CircularProgressIndicator(
                          strokeWidth: 1,
                          color: widget.me
                              ? widget.meFgColor
                              : widget.contactFgColor,
                        ),
                      );

                  if (hasCustomIcons) {
                    return SizedBox(
                      width: buttonSize,
                      height: buttonSize,
                      child: Center(child: loading),
                    );
                  }

                  return Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: widget.me
                          ? widget.meFgColor
                          : widget.contactPlayIconBgColor,
                    ),
                    width: buttonSize,
                    height: buttonSize,
                    child: Center(child: loading),
                  );
                }

                final iconColor = widget.me
                    ? widget.mePlayIconColor
                    : widget.contactPlayIconColor;
                final iconWidget = isPlaying
                    ? (widget.pauseIcon ??
                        Icon(
                          Icons.pause,
                          color: iconColor,
                        ))
                    : (widget.playIcon ??
                        Icon(
                          Icons.play_arrow,
                          color: iconColor,
                        ));

                if (hasCustomIcons) {
                  return SizedBox(
                    width: buttonSize,
                    height: buttonSize,
                    child: Center(child: iconWidget),
                  );
                }

                return Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: widget.me
                        ? widget.meFgColor
                        : widget.contactPlayIconBgColor,
                  ),
                  width: buttonSize,
                  height: buttonSize,
                  child: Center(child: iconWidget),
                );
              }),
            ),
            IsmChatDimens.boxWidth14,
            Obx(
              () => DurationWithNoise(
                widget: widget,
                audioConfigurationDone: audioConfigurationDone,
                animationController: _animationController,
                remainingTime: remainingTime,
                noise: widget.noise,
              ),
            ),
          ],
        ),
      );
  }

  void _startPlaying() async {
    IsmChatLog.info(widget.audioSrc);
    final other = _playing;
    if (other != null && !identical(other, this)) other._pauseForOther();
    _playing = this;
    try {
      if (!(widget.audioSrc ?? '').isValidUrl) {
        await _ensurePlayer().play(DeviceFileSource(widget.audioSrc ?? ''));
      } else {
        await _ensurePlayer().play(UrlSource(widget.audioSrc ?? ''));
      }
      // forward() throws without a duration; the duration listener starts
      // the progress once the player knows the length.
      final animation = _animationController;
      if (animation?.duration != null) await animation?.forward();
    } catch (e) {
      isPlaying = false;
      if (mounted) setState(() {});
      IsmChatLog.error('Audio paly error $e');
    }
  }

  void _stopPlaying() async {
    _animationController?.stop();
    await _player?.pause();
  }

  /// Another voice note started playing.
  void _pauseForOther() {
    if (!isPlaying) return;
    _stopPlaying();
    isPlaying = false;
  }

  void _setDuration() async {
    if (widget.duration != null) {
      _audioDuration = widget.duration;
    } else {
      _audioDuration = await _probeDuration(widget.audioSrc ?? '');
      if (!mounted) return;
    }
    _animationController = AnimationController(
      vsync: this,
      lowerBound: 0,
      upperBound: noiseWidth,
      duration: _audioDuration,
    );

    _animationController?.addListener(() {
      if (_animationController?.isCompleted ?? false) {
        _animationController?.reset();
        isPlaying = false;
        if (mounted) setState(() {});
      }
    });

    remainingTime = _audioDuration?.formatDuration ?? '';
    audioConfigurationDone = true;
  }

  /// Reads the clip length without playing it, then releases the player.
  ///
  /// Uses the same player library as playback (a second audio library was
  /// shipped only for this). Local recordings are files, not URLs: the old
  /// probe handed their path to a URL loader, which failed.
  static Future<Duration?> _probeDuration(String source) async {
    if (source.trim().isEmpty) return null;
    final probe = AudioPlayer();
    try {
      await probe.setSource(
        source.isValidUrl ? UrlSource(source) : DeviceFileSource(source),
      );
      final duration = await probe.getDuration();
      return duration != null && duration > Duration.zero ? duration : null;
    } catch (e) {
      IsmChatLog.error('Audio duration probe failed: $e');
      return null;
    } finally {
      unawaited(probe.dispose());
    }
  }

  void _changePlayingStatus() {
    if (isPlaying) {
      _stopPlaying();
      isPlaying = false;
    } else {
      _startPlaying();
      isPlaying = true;
    }
  }

  @override
  void dispose() {
    if (identical(_playing, this)) _playing = null;
    _stateSubscription?.cancel();
    _positionSubscription?.cancel();
    _durationSubscription?.cancel();
    _player?.dispose();
    _animationController?.dispose();
    super.dispose();
  }
}
