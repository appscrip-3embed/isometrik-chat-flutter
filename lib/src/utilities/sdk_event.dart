import 'package:flutter/foundation.dart';

/// Where an [IsmChatSdkEvent] came from.
enum IsmChatEventSource {
  /// Chat REST API calls (including repository failures).
  api,

  /// The realtime MQTT connection.
  mqtt,

  /// Media upload (presigned URL) and download.
  media,

  /// Other SDK internals (notifications, screen setup, cleanup).
  internal,
}

/// Failure category of an [IsmChatSdkEvent]. Use [wireName] for tags.
enum IsmChatEventErrorType {
  timeout('timeout'),
  socket('socket'),
  http4xx('http_4xx'),
  http5xx('http_5xx'),
  exception('exception'),
  disconnect('disconnect');

  const IsmChatEventErrorType(this.wireName);

  /// Stable snake_case name, safe to use as a Sentry tag value.
  final String wireName;
}

/// Sanitized stand-in for an exception raised inside the SDK.
///
/// The SDK never forwards raw exceptions: some carry request URLs with query
/// params (`ClientException.uri`), response or message text
/// (`FormatException.source`) or request headers (`DioException`).
/// [originalType] keeps the class name for grouping.
@immutable
class IsmChatSdkException implements Exception {
  const IsmChatSdkException(this.originalType, this.message);

  /// Runtime type name of the original exception, e.g. `ClientException`.
  final String originalType;

  /// Sanitized message (no URLs, at most 160 characters).
  final String message;

  @override
  String toString() => '$originalType: $message';
}

/// Error or analytics event emitted through `IsmChatConfig.onEvent`.
///
/// Events never contain headers, request or response bodies, message text,
/// media URLs, or raw user ids (MQTT [topic]s are hashed). [endpoint] is the
/// URL path only.
///
/// Successful API calls are emitted too (`isError: false`). Send those as
/// breadcrumbs and report only `isError: true` events as errors.
///
/// See `docs/ANALYTICS_EVENTS.md` for the event catalog.
@immutable
class IsmChatSdkEvent {
  const IsmChatSdkEvent({
    required this.source,
    required this.name,
    required this.isError,
    this.endpoint,
    this.method,
    this.statusCode,
    this.durationMs,
    this.errorType,
    this.message,
    this.conversationId,
    this.messageId,
    this.topic,
    this.operation,
    this.exception,
    this.stackTrace,
  });

  final IsmChatEventSource source;

  /// Event name, e.g. `api_result`, `repo_error`, `mqtt_disconnected`.
  final String name;

  final bool isError;

  /// URL path only (no host, no query), e.g. `/chat/messages`.
  final String? endpoint;

  /// HTTP method (`GET`, `POST`, ...).
  final String? method;

  /// HTTP status code, when there was a response.
  final int? statusCode;

  final int? durationMs;

  final IsmChatEventErrorType? errorType;

  /// Short sanitized description, at most 160 characters.
  final String? message;

  final String? conversationId;

  final String? messageId;

  /// MQTT topic with the user id replaced by a short hash.
  final String? topic;

  /// SDK operation that failed, e.g. the repository method name for
  /// `repo_error`.
  final String? operation;

  /// Sanitized exception ([IsmChatSdkException]), if any.
  final Object? exception;

  final StackTrace? stackTrace;

  /// Plain map without [exception] and [stackTrace], e.g. for Sentry
  /// breadcrumb `data`. Null fields are left out.
  Map<String, Object> toMap() => {
        'source': source.name,
        'name': name,
        'isError': isError,
        if (endpoint != null) 'endpoint': endpoint!,
        if (method != null) 'method': method!,
        if (statusCode != null) 'statusCode': statusCode!,
        if (durationMs != null) 'durationMs': durationMs!,
        if (errorType != null) 'errorType': errorType!.wireName,
        if (message != null) 'message': message!,
        if (conversationId != null) 'conversationId': conversationId!,
        if (messageId != null) 'messageId': messageId!,
        if (topic != null) 'topic': topic!,
        if (operation != null) 'operation': operation!,
      };

  @override
  String toString() => 'IsmChatSdkEvent(${toMap()})';
}
