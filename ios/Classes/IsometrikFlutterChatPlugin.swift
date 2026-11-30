import Flutter
import UIKit

public class IsometrikChatFlutterPlugin: NSObject, FlutterPlugin {
  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "isometrik_chat_flutter", binaryMessenger: registrar.messenger())
    let instance = IsometrikChatFlutterPlugin()
    registrar.addMethodCallDelegate(instance, channel: channel)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "getPlatformVersion":
      result("iOS " + UIDevice.current.systemVersion)
    case "skipNextKeyboardAnimation":
      IsometrikChatFlutterPlugin.skipNextKeyboardAnimation()
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: - Keyboard

  /// UIKit reads `areAnimationsEnabled` a little after the keyboard is asked
  /// to show. Flutter's engine waits the same time for its interactive
  /// dismissal (FlutterTextInputPlugin `showKeyboardAndRemoveScreenshot`).
  private static let animationRestoreDelay: TimeInterval = 0.1

  /// Pending re-enable. Static because the UIKit flag is app-wide, also with
  /// several Flutter engines. Main thread only.
  private static var pendingRestore: DispatchWorkItem?

  /// Shows or hides the keyboard without its slide when the composer swaps it
  /// with the emoji or attachment panel. Dart sends this just before the
  /// text input show / hide message; both run in order on the main queue.
  private static func skipNextKeyboardAnimation() {
    if let pending = pendingRestore {
      pending.cancel()
    } else if UIView.areAnimationsEnabled {
      UIView.setAnimationsEnabled(false)
    } else {
      // Turned off by the host app: it stays in charge of turning it back on.
      return
    }

    let restore = DispatchWorkItem {
      pendingRestore = nil
      UIView.setAnimationsEnabled(true)
    }
    pendingRestore = restore
    DispatchQueue.main.asyncAfter(deadline: .now() + animationRestoreDelay, execute: restore)
  }
}
