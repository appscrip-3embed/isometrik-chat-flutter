import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// Swaps the soft keyboard and a composer panel in place. Internal: shared by
/// the channel and thread controllers, not exported.
///
/// The panel sits behind the keyboard ([IsmChatComposerPanelLayout]). On iOS
/// the keyboard's own slide is skipped for a swap, so it replaces the panel
/// (and the reverse) without motion. Other platforms keep their system
/// animation, over a panel that stays still.
class IsmChatComposerKeyboard {
  const IsmChatComposerKeyboard._();

  static const MethodChannel _channel = MethodChannel('isometrik_chat_flutter');

  static int _hideRequest = 0;

  static bool get _isKeyboardVisible =>
      WidgetsBinding.instance.platformDispatcher.views
          .any((view) => view.viewInsets.bottom > 0);

  /// Focuses [node]. With [overPanel] the keyboard replaces the open panel.
  static void show(FocusNode node, {required bool overPanel}) {
    if (overPanel) prepareShowOverPanel(node);
    node.requestFocus();
  }

  /// Call before [node] gains focus while a panel is open, so this reaches
  /// the platform ahead of Flutter's own "show keyboard" message.
  static void prepareShowOverPanel(FocusNode node) {
    if (!node.hasFocus && !_isKeyboardVisible) _skipNextAnimation();
  }

  /// Hides the keyboard to reveal the panel that is opening behind it.
  ///
  /// Waits two frames so the panel is on screen first; hiding sooner would
  /// flash the background. Does nothing if [isPanelOpen] is false by then.
  static void hideBehindPanel(bool Function() isPanelOpen) {
    final request = ++_hideRequest;
    if (!_isKeyboardVisible) {
      IsmChatUtility.hideKeyboard();
      return;
    }
    unawaited(_hideAfterPaint(request, isPanelOpen));
  }

  static Future<void> _hideAfterPaint(
    int request,
    bool Function() isPanelOpen,
  ) async {
    // endOfFrame schedules a frame when idle, so this cannot stall.
    await SchedulerBinding.instance.endOfFrame;
    await SchedulerBinding.instance.endOfFrame;
    if (request != _hideRequest || !isPanelOpen()) return;
    _skipNextAnimation();
    IsmChatUtility.hideKeyboard();
  }

  static void _skipNextAnimation() {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) return;
    unawaited(
      _channel.invokeMethod<void>('skipNextKeyboardAnimation').catchError(
        (Object error) {
          // Only cosmetic: the keyboard slides as usual.
          IsmChatLog.error('skipNextKeyboardAnimation failed: $error');
        },
      ),
    );
  }
}
