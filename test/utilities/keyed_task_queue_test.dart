import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/src/utilities/keyed_task_queue.dart';

void main() {
  Future<void> flush() => Future<void>.delayed(Duration.zero);

  test('same key runs in order, one at a time', () async {
    final queue = IsmChatKeyedTaskQueue();
    final first = Completer<void>();
    final log = <String>[];
    queue
      ..add('a', () async {
        log.add('1 start');
        await first.future;
        log.add('1 end');
      })
      ..add('a', () async => log.add('2'));
    await flush();
    expect(log, ['1 start']);

    first.complete();
    await flush();
    expect(log, ['1 start', '1 end', '2']);
  });

  test('never runs more than maxConcurrent keys', () async {
    final queue = IsmChatKeyedTaskQueue(maxConcurrent: 2);
    final gates = List.generate(5, (_) => Completer<void>());
    var running = 0;
    var most = 0;
    for (var i = 0; i < gates.length; i++) {
      queue.add('key-$i', () async {
        running++;
        if (running > most) most = running;
        await gates[i].future;
        running--;
      });
    }
    for (final gate in gates) {
      await flush();
      gate.complete();
    }
    await flush();
    expect(most, 2);
    expect(running, 0);
  });

  test('a busy key does not hold up the others', () async {
    final queue = IsmChatKeyedTaskQueue(maxConcurrent: 1);
    final log = <String>[];
    queue
      ..add('busy', () async => log.add('busy 1'))
      ..add('busy', () async => log.add('busy 2'))
      ..add('busy', () async => log.add('busy 3'))
      ..add('other', () async => log.add('other'));
    await flush();
    expect(log.indexOf('other'), lessThan(log.indexOf('busy 3')));
    expect(
        log.where((e) => e.startsWith('busy')), ['busy 1', 'busy 2', 'busy 3']);
  });

  test('a failed task does not stop the next one', () async {
    final queue = IsmChatKeyedTaskQueue(maxConcurrent: 1);
    final log = <String>[];
    queue
      ..add('a', () async => throw StateError('network'))
      ..add('a', () async => log.add('next'));
    await flush();
    expect(log, ['next']);
  });

  test('clear drops tasks that have not started', () async {
    final queue = IsmChatKeyedTaskQueue();
    final gate = Completer<void>();
    final log = <String>[];
    queue
      ..add('a', () => gate.future)
      ..add('a', () async => log.add('dropped'))
      ..clear();
    gate.complete();
    await flush();
    expect(log, isEmpty);

    queue.add('a', () async => log.add('new'));
    await flush();
    expect(log, ['new']);
  });
}
