import 'dart:async';
import 'dart:collection';

import 'package:isometrik_chat_flutter/src/utilities/chat_log.dart';

/// Runs tasks in the background without making the caller wait.
///
/// Tasks with the same key run one at a time, in the order they were added.
/// At most [maxConcurrent] keys run at once, and keys take turns so a busy one
/// cannot hold up the rest. A failed task is logged and the next one runs.
class IsmChatKeyedTaskQueue {
  IsmChatKeyedTaskQueue({this.maxConcurrent = 4}) : assert(maxConcurrent > 0);

  final int maxConcurrent;

  /// Tasks not started yet, by key; the first key goes next.
  final Map<String, Queue<Future<void> Function()>> _waiting = {};
  final Set<String> _running = {};

  void add(String key, Future<void> Function() task) {
    _waiting.putIfAbsent(key, Queue.new).add(task);
    _startNext();
  }

  /// Drops every task that has not started.
  void clear() => _waiting.clear();

  void _startNext() {
    while (_running.length < maxConcurrent) {
      String? key;
      for (final candidate in _waiting.keys) {
        if (!_running.contains(candidate)) {
          key = candidate;
          break;
        }
      }
      if (key == null) return;

      final tasks = _waiting.remove(key)!;
      final task = tasks.removeFirst();
      // Back of the line, so other keys get their turn.
      if (tasks.isNotEmpty) _waiting[key] = tasks;
      _running.add(key);
      unawaited(_run(key, task));
    }
  }

  Future<void> _run(String key, Future<void> Function() task) async {
    try {
      await task();
    } catch (e, st) {
      IsmChatLog.error('Background task for $key failed: $e', st);
    } finally {
      _running.remove(key);
      _startNext();
    }
  }
}
