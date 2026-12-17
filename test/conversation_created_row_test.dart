import 'package:flutter_test/flutter_test.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

IsmChatMessageModel _msg({
  required int sentAt,
  String? id,
  IsmChatCustomMessageType type = IsmChatCustomMessageType.text,
  String? userId,
}) => IsmChatMessageModel(
  body: id ?? '',
  customType: type,
  sentAt: sentAt,
  sentByMe: true,
  messageId: id,
  userId: userId,
);

IsmChatMessageModel _created(int sentAt, {String? userId}) => _msg(
  sentAt: sentAt,
  type: IsmChatCustomMessageType.conversationCreated,
  userId: userId,
);

int _createdCount(List<IsmChatMessageModel> messages) => messages
    .where((m) => m.customType == IsmChatCustomMessageType.conversationCreated)
    .length;

void main() {
  group('IsmChatPageViewModel.withSingleConversationCreatedRow', () {
    test('server row later than the first message: one row, moved to top', () {
      final result = IsmChatPageViewModel.withSingleConversationCreatedRow([
        _msg(id: 'share', sentAt: 1000),
        _created(1200, userId: 'creator'),
        _msg(id: 'video', sentAt: 5000),
      ], now: 9999);

      expect(_createdCount(result), 1);
      expect(
        result.first.customType,
        IsmChatCustomMessageType.conversationCreated,
      );
      expect(result.first.sentAt, 995);
      expect(result.first.userId, 'creator');
      expect(result.map((m) => m.messageId).skip(1), ['share', 'video']);
    });

    test('server row already first is kept as is', () {
      final created = _created(500, userId: 'creator');
      final result = IsmChatPageViewModel.withSingleConversationCreatedRow([
        created,
        _msg(id: 'a', sentAt: 1000),
      ], now: 9999);

      expect(_createdCount(result), 1);
      expect(identical(result.first, created), isTrue);
    });

    test('several stored rows collapse to the earliest', () {
      final result = IsmChatPageViewModel.withSingleConversationCreatedRow([
        _created(300, userId: 'first'),
        _msg(id: 'a', sentAt: 1000),
        _created(2000, userId: 'second'),
      ], now: 9999);

      expect(_createdCount(result), 1);
      expect(result.first.userId, 'first');
      expect(result.first.sentAt, 300);
    });

    test('no stored row: placeholder above the first message', () {
      final result = IsmChatPageViewModel.withSingleConversationCreatedRow([
        _msg(id: 'a', sentAt: 1000),
      ], now: 9999);

      expect(_createdCount(result), 1);
      expect(result.first.sentAt, 995);
    });

    test('empty chat gets one placeholder at now', () {
      final result = IsmChatPageViewModel.withSingleConversationCreatedRow(
        [],
        now: 9999,
      );

      expect(result, hasLength(1));
      expect(result.first.sentAt, 9999);
    });

    test('only a placeholder is not doubled', () {
      final result = IsmChatPageViewModel.withSingleConversationCreatedRow([
        _created(9000),
      ], now: 9999);

      expect(result, hasLength(1));
      expect(result.first.sentAt, 9000);
    });
  });
}
