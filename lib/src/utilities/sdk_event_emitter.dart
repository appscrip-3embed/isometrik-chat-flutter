// SDK-internal: intentionally NOT exported from the package barrel, so the
// emitter, masker and media Dio factory are not public API. Import it with
// `package:isometrik_chat_flutter/src/utilities/sdk_event_emitter.dart`.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// Builds and delivers [IsmChatSdkEvent]s to `IsmChatConfig.onEvent`.
///
/// Every public helper is safe to call from any SDK code path: it is a no-op
/// without a host callback, and it never throws (a failing host callback is
/// swallowed and logged in debug).
abstract final class IsmChatSdkEvents {
  /// Max length of [IsmChatSdkEvent.message].
  static const int maxMessageLength = 160;

  static final Expando<bool> _reported = Expando<bool>('ismChatReported');
  static final RegExp _urlPattern = RegExp(r'https?://\S+');

  static bool get enabled => IsmChatConfig.onEvent != null;

  /// Delivers [event] to the host. Never throws.
  static void emit(IsmChatSdkEvent event) {
    final callback = IsmChatConfig.onEvent;
    if (callback == null) return;
    try {
      callback(event);
    } catch (e, st) {
      IsmChatLog.error('IsmChatConfig.onEvent threw: $e', st);
    }
  }

  // ---------------------------------------------------------------- api

  /// `api_result` (or `media_upload_result` for presigned uploads) for a call
  /// that got an HTTP response.
  static void apiResponse({
    required String method,
    required String? endpoint,
    required int statusCode,
    required int durationMs,
    bool isMediaUpload = false,
  }) {
    if (!enabled) return;
    final isError = statusCode < 200 || statusCode > 299;
    emit(IsmChatSdkEvent(
      source: isMediaUpload ? IsmChatEventSource.media : IsmChatEventSource.api,
      name: isMediaUpload ? 'media_upload_result' : 'api_result',
      isError: isError,
      endpoint: endpoint,
      method: method,
      statusCode: statusCode,
      durationMs: durationMs,
      errorType: isError ? errorTypeForStatus(statusCode) : null,
      message: isError ? 'HTTP $statusCode' : null,
    ));
  }

  /// `api_result` for a call that failed without a response (timeout,
  /// socket, other exception). Marks [error] as reported so the repository
  /// catch that sees the rethrown error does not report it again.
  static void apiFailure({
    required String method,
    required String? endpoint,
    required int durationMs,
    required Object error,
    required StackTrace stackTrace,
    bool isMediaUpload = false,
  }) {
    markReported(error);
    if (!enabled) return;
    emit(IsmChatSdkEvent(
      source: isMediaUpload ? IsmChatEventSource.media : IsmChatEventSource.api,
      name: isMediaUpload ? 'media_upload_result' : 'api_result',
      isError: true,
      endpoint: endpoint,
      method: method,
      durationMs: durationMs,
      errorType: errorTypeFor(error),
      message: sanitizeMessage(error),
      exception: sanitizeException(error),
      stackTrace: stackTrace,
    ));
  }

  // --------------------------------------------------------- repository

  /// `repo_error` from a repository catch. Skipped when the API wrapper
  /// already reported the same error object.
  static void repoError(
    String operation,
    Object error,
    StackTrace stackTrace, {
    String? conversationId,
    String? messageId,
  }) {
    if (!enabled || wasReported(error)) return;
    markReported(error);
    emit(IsmChatSdkEvent(
      source: IsmChatEventSource.api,
      name: 'repo_error',
      isError: true,
      operation: operation,
      errorType: errorTypeFor(error),
      message: sanitizeMessage(error),
      conversationId: _nonEmpty(conversationId),
      messageId: _nonEmpty(messageId),
      exception: sanitizeException(error),
      stackTrace: stackTrace,
    ));
  }

  // --------------------------------------------------------------- mqtt

  static void mqtt(
    String name, {
    required bool isError,
    IsmChatEventErrorType? errorType,
    String? message,
    String? topic,
    String? topicUserId,
    int? durationMs,
    Object? error,
    StackTrace? stackTrace,
  }) {
    if (!enabled) return;
    emit(IsmChatSdkEvent(
      source: IsmChatEventSource.mqtt,
      name: name,
      isError: isError,
      errorType: errorType ?? (error != null ? errorTypeFor(error) : null),
      message: message != null
          ? truncate(message)
          : (error != null ? sanitizeMessage(error) : null),
      topic: topic == null ? null : hashTopic(topic, userId: topicUserId),
      durationMs: durationMs,
      exception: error == null ? null : sanitizeException(error),
      stackTrace: stackTrace,
    ));
  }

  // ----------------------------------------------------------- internal

  static void internal(
    String name, {
    required bool isError,
    Object? error,
    StackTrace? stackTrace,
    String? conversationId,
    String? messageId,
  }) {
    if (!enabled) return;
    emit(IsmChatSdkEvent(
      source: IsmChatEventSource.internal,
      name: name,
      isError: isError,
      errorType: error == null ? null : IsmChatEventErrorType.exception,
      message: error == null ? null : sanitizeMessage(error),
      conversationId: _nonEmpty(conversationId),
      messageId: _nonEmpty(messageId),
      exception: error == null ? null : sanitizeException(error),
      stackTrace: stackTrace,
    ));
  }

  // ------------------------------------------------------------ helpers

  /// Remembers that [error] was already emitted.
  static void markReported(Object? error) {
    if (!_canExpando(error)) return;
    _reported[error!] = true;
  }

  static bool wasReported(Object? error) =>
      _canExpando(error) && (_reported[error!] ?? false);

  // Expando rejects strings, numbers, booleans, records and null.
  static bool _canExpando(Object? o) =>
      o != null && o is! String && o is! num && o is! bool && o is! Record;

  static IsmChatEventErrorType errorTypeForStatus(int statusCode) =>
      statusCode >= 500
          ? IsmChatEventErrorType.http5xx
          : IsmChatEventErrorType.http4xx;

  static IsmChatEventErrorType errorTypeFor(Object error) {
    if (error is TimeoutException) return IsmChatEventErrorType.timeout;
    if (error is SocketException ||
        error is TlsException ||
        error is http.ClientException) {
      return IsmChatEventErrorType.socket;
    }
    if (error is DioException) return _dioErrorType(error);
    return IsmChatEventErrorType.exception;
  }

  /// Short description of [error] without URLs, payloads or headers.
  static String sanitizeMessage(Object error) {
    final String raw;
    if (error is http.ClientException) {
      raw = error.message; // not toString(): that appends the request uri
    } else if (error is SocketException) {
      raw = [error.message, error.osError?.message]
          .whereType<String>()
          .where((s) => s.isNotEmpty)
          .join(': ');
    } else if (error is TlsException) {
      raw = error.message;
    } else if (error is FormatException) {
      raw = error.message; // not source: it holds the payload text
    } else if (error is TimeoutException) {
      raw = error.message ?? 'timed out';
    } else if (error is DioException) {
      final status = error.response?.statusCode;
      raw = status == null ? error.type.name : '${error.type.name} $status';
    } else if (error is IsmChatSdkException) {
      raw = error.message;
    } else {
      raw = error.toString();
    }
    return truncate(raw.replaceAll(_urlPattern, '<url>'));
  }

  static IsmChatSdkException sanitizeException(Object error) =>
      error is IsmChatSdkException
          ? error
          : IsmChatSdkException(
              error.runtimeType.toString(),
              sanitizeMessage(error),
            );

  static String truncate(String value) => value.length <= maxMessageLength
      ? value
      : '${value.substring(0, maxMessageLength - 1)}…';

  /// Replaces [userId] (default: the signed-in user's id) in [topic] with a
  /// 12-char sha256 prefix, so topics can be grouped without exposing the id.
  static String hashTopic(String topic, {String? userId}) {
    userId ??= _currentUserId();
    if (userId == null || userId.isEmpty || !topic.contains(userId)) {
      return topic;
    }
    return topic.replaceAll(userId, hashId(userId));
  }

  static String hashId(String id) =>
      sha256.convert(utf8.encode(id)).toString().substring(0, 12);

  static String? _currentUserId() {
    if (!IsmChatConfig.configInitilized) return null;
    try {
      return IsmChatConfig.communicationConfig.userConfig.userId;
    } catch (_) {
      return null; // communicationConfig is `late`
    }
  }

  static String? _nonEmpty(String? s) => (s == null || s.isEmpty) ? null : s;

  static IsmChatEventErrorType _dioErrorType(DioException e) {
    // Name-based so a dio upgrade that adds enum values still compiles.
    switch (e.type.name) {
      case 'connectionTimeout':
      case 'sendTimeout':
      case 'receiveTimeout':
      case 'transformTimeout':
        return IsmChatEventErrorType.timeout;
      case 'connectionError':
      case 'badCertificate':
        return IsmChatEventErrorType.socket;
      case 'badResponse':
        return errorTypeForStatus(e.response?.statusCode ?? 400);
      default:
        final inner = e.error;
        if (inner is SocketException || inner is TlsException) {
          return IsmChatEventErrorType.socket;
        }
        return IsmChatEventErrorType.exception;
    }
  }
}

/// Dio for media downloads, with an error hook that emits
/// `media_download_failed` (`source: media`).
abstract final class IsmChatMediaHttp {
  static Dio createDio([BaseOptions? options]) =>
      Dio(options)..interceptors.add(errorInterceptor());

  /// Exposed for tests.
  static InterceptorsWrapper errorInterceptor() => InterceptorsWrapper(
        onError: (err, handler) {
          reportDownloadError(err);
          handler.next(err);
        },
      );

  /// Emits `media_download_failed` for [err]. User cancellation is ignored.
  /// The media URL and request options are never forwarded.
  static void reportDownloadError(DioException err) {
    if (err.type == DioExceptionType.cancel) return;
    if (!IsmChatSdkEvents.enabled) return;
    IsmChatSdkEvents.emit(IsmChatSdkEvent(
      source: IsmChatEventSource.media,
      name: 'media_download_failed',
      isError: true,
      method: err.requestOptions.method,
      statusCode: err.response?.statusCode,
      errorType: IsmChatSdkEvents.errorTypeFor(err),
      message: IsmChatSdkEvents.sanitizeMessage(err),
      exception: IsmChatSdkEvents.sanitizeException(err),
      stackTrace: err.stackTrace,
    ));
  }
}

/// Masks secrets in debug request/response logs.
abstract final class IsmChatLogMasker {
  static const Set<String> _secretKeys = {
    'licensekey',
    'appsecret',
    'usertoken',
    'usersecret',
    'authorization',
    'accesstoken',
    'refreshtoken',
    'password',
    'token',
  };

  static bool isSecretKey(String key) =>
      _secretKeys.contains(key.toLowerCase());

  /// `abcd…(32)`: first 4 chars and the length.
  static String maskValue(Object? value) {
    final s = value?.toString() ?? '';
    if (s.isEmpty) return s;
    if (s.length <= 4) return '***';
    return '${s.substring(0, 4)}…(${s.length})';
  }

  static Map<String, String> headers(Map<String, String> headers) => {
        for (final e in headers.entries)
          e.key: isSecretKey(e.key) ? maskValue(e.value) : e.value,
      };

  /// Masks a JSON-like payload recursively. Bytes become `<N bytes>`.
  static Object? payload(Object? value) {
    if (value is Uint8List) return '<${value.length} bytes>';
    // Raw byte lists (uploads) can be megabytes; short int lists are JSON.
    if (value is List<int> && value.length > 64) {
      return '<${value.length} bytes>';
    }
    if (value is Map) {
      return {
        for (final e in value.entries)
          e.key: e.key is String && isSecretKey(e.key as String)
              ? maskValue(e.value)
              : payload(e.value),
      };
    }
    if (value is List) return value.map(payload).toList();
    return value;
  }

  /// Masks [body] when it is JSON, otherwise returns it unchanged.
  static String body(String body) {
    if (body.isEmpty) return body;
    final first = body.trimLeft();
    if (!first.startsWith('{') && !first.startsWith('[')) return body;
    try {
      return jsonEncode(payload(jsonDecode(body)));
    } catch (_) {
      return body;
    }
  }
}
