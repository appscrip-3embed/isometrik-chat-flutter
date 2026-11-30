import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Sent to iOS just before a keyboard <-> composer panel swap.
const skipKeyboardSlide = 'skipNextKeyboardAnimation';

/// Records, in order, the messages that decide how the keyboard moves:
/// [skipKeyboardSlide], `TextInput.show` and `TextInput.hide`. Handlers are
/// removed when the test ends.
///
/// Flutter can send "show" twice for one focus change, so a repeated show or
/// hide is recorded once.
List<String> recordKeyboardCalls() {
  const plugin = MethodChannel('isometrik_chat_flutter');
  final calls = <String>[];
  final messenger = TestDefaultBinaryMessengerBinding
      .instance.defaultBinaryMessenger
    ..setMockMethodCallHandler(plugin, (call) async {
      calls.add(call.method);
      return null;
    })
    ..setMockMethodCallHandler(SystemChannels.textInput, (call) async {
      final isShowOrHide =
          call.method == 'TextInput.show' || call.method == 'TextInput.hide';
      if (isShowOrHide && (calls.isEmpty || calls.last != call.method)) {
        calls.add(call.method);
      }
      return null;
    });
  addTearDown(() {
    messenger
      ..setMockMethodCallHandler(plugin, null)
      ..setMockMethodCallHandler(SystemChannels.textInput, null);
  });
  return calls;
}
