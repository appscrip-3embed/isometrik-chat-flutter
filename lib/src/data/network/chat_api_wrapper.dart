import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/utilities/sdk_event_emitter.dart';

class IsmChatApiWrapper {
  /// Creates the wrapper.
  ///
  /// Both parameters exist for test injection and are optional, so production
  /// code keeps calling `IsmChatApiWrapper()`:
  /// - `client`: an [http.Client] (e.g. `MockClient` from
  ///   `package:http/testing.dart`). When null, [IsmChatConfig.httpClient]
  ///   is used, then the SDK's shared client (see [closeSharedClient]).
  /// - `timeout`: request timeout. Tests shorten it to exercise the
  ///   timeout branch without waiting 60 seconds.
  IsmChatApiWrapper({
    http.Client? client,
    this.timeout = const Duration(seconds: 60),
  }) : _client = client;

  final http.Client? _client;

  /// Maximum time a single request may take before a timeout response
  /// (`errorCode: 1000`) is returned.
  final Duration timeout;

  /// One long-lived client shared by every wrapper instance.
  ///
  /// A client per request (the previous behaviour) opened a new TCP and TLS
  /// connection for every API call: a full handshake, often 100-300 ms on
  /// mobile networks, in front of every send, receipt and page load. A
  /// shared client keeps connections alive and reuses them.
  static http.Client? _sharedClient;

  /// Closes the SDK-owned client and aborts its in-flight requests. Called
  /// on logout; the next request opens a new one. Never touches a client
  /// passed to the constructor or set in [IsmChatConfig.httpClient].
  static void closeSharedClient() {
    _sharedClient?.close();
    _sharedClient = null;
  }

  /// Runs [request] with the injected client (constructor, then
  /// [IsmChatConfig.httpClient], read per call), else with the shared
  /// client. Injected clients are never closed here.
  Future<http.Response> _withClient(
    Future<http.Response> Function(http.Client client) request,
  ) =>
      request(
        _client ??
            IsmChatConfig.httpClient ??
            (_sharedClient ??= http.Client()),
      );

  // Future<IsmChatResponseModel> _handleNoInternet(bool showDailog) async {
  //   IsmChatLog.error('----- Internet not working -----');
  //   if (showDailog && Get.isDialogOpen == false) {
  //     await IsmChatUtility.showErrorDialog(IsmChatStrings.noInternet);
  //   }

  //   return const IsmChatResponseModel(
  //     data: IsmChatStrings.noInternet,
  //     errorCode: 1000,
  //     hasError: true,
  //   );
  // }

  /// [notifyInvalidate] false keeps an error status of this call from
  /// reaching [IsmChatConfig.chatInvalidate]. For best-effort calls (push
  /// token registration) whose failure says nothing about the session: a
  /// host that logs out on `chatInvalidate` must not log out because of one,
  /// nor loop when one runs inside `logout()`.
  Future<IsmChatResponseModel> get(
    String api, {
    bool showLoader = false,
    bool showDailog = true,
    required Map<String, String> headers,
    bool notifyInvalidate = true,
  }) =>
      _send(
        'GET',
        api,
        headers: headers,
        showLoader: showLoader,
        notifyInvalidate: notifyInvalidate,
        request: (client, uri) => client.get(uri, headers: headers),
      );

  Future<IsmChatResponseModel> post(
    String api, {
    required dynamic payload,
    required Map<String, String> headers,
    bool showLoader = false,
    bool showDailog = true,
    bool notifyInvalidate = true,
  }) =>
      _send(
        'POST',
        api,
        headers: headers,
        showLoader: showLoader,
        notifyInvalidate: notifyInvalidate,
        logPayload: payload,
        request: (client, uri) =>
            client.post(uri, body: jsonEncode(payload), headers: headers),
      );

  Future<IsmChatResponseModel> put(
    String api, {
    required dynamic payload,
    required Map<String, String> headers,
    bool showLoader = false,
    bool forAwsUpload = false,
    bool showDailog = true,
  }) =>
      _send(
        'PUT',
        api,
        headers: headers,
        showLoader: showLoader,
        logPayload: payload,
        isPresignedUpload: forAwsUpload,
        request: (client, uri) => client.put(
          uri,
          body: forAwsUpload ? payload : jsonEncode(payload),
          headers: headers,
        ),
      );

  /// Response of an upload stopped by [IsmChatUpload.cancel].
  static const int uploadCancelledCode = 499;

  /// PUTs [body] to a presigned storage URL as a stream: a file is read in
  /// chunks as the socket takes them, never whole in memory.
  ///
  /// [upload] gets progress and can cancel; a cancelled upload returns
  /// [uploadCancelledCode] without reporting a failure. There is no overall
  /// deadline (a large video on a slow uplink takes minutes): the request
  /// gives up when no bytes moved for [timeout].
  Future<IsmChatResponseModel> upload(
    String api,
    IsmChatUploadBody body, {
    IsmChatUpload? upload,
    bool showLoader = false,
  }) async {
    const method = 'PUT';
    const endpoint = 'presigned_upload';
    final uri = Uri.parse(api);
    if (kDebugMode) {
      // The query holds the signature.
      IsmChatLog('Request - $method ${uri.replace(query: '')} '
          '(${body.length} bytes)');
    }
    if (upload?.isCancelled == true) return _cancelledUpload;
    if (showLoader) IsmChatUtility.showLoader();
    final stopwatch = Stopwatch()..start();
    final abort = Completer<void>();
    var stalled = false;
    Timer? watchdog;
    void kick() {
      watchdog?.cancel();
      watchdog = Timer(timeout, () {
        stalled = true;
        if (!abort.isCompleted) abort.complete();
      });
    }

    unawaited(upload?.whenCancelled.then((_) {
      if (!abort.isCompleted) abort.complete();
    }));
    upload?.startPart(body.length);
    try {
      kick();
      final response = await _withClient((client) async {
        final request = _IsmChatUploadRequest(
          uri,
          body.read().map((chunk) {
            kick();
            upload?.addSent(chunk.length);
            return chunk;
          }),
          abort.future,
        )..contentLength = body.length;
        final streamed = await client.send(request);
        kick();
        return http.Response.fromStream(streamed);
      });
      if (showLoader) IsmChatUtility.closeLoader();
      final result = _processResponse(response: response, apiUrl: api);
      IsmChatSdkEvents.apiResponse(
        method: method,
        endpoint: endpoint,
        statusCode: response.statusCode,
        durationMs: stopwatch.elapsedMilliseconds,
        isMediaUpload: true,
      );
      return result;
    } catch (e, st) {
      _closeLoaderOnFailure(showLoader: showLoader);
      if (upload?.isCancelled == true && !stalled) return _cancelledUpload;
      final error = stalled
          ? TimeoutException('Upload stalled', timeout)
          : e;
      IsmChatSdkEvents.apiFailure(
        method: method,
        endpoint: endpoint,
        durationMs: stopwatch.elapsedMilliseconds,
        error: error,
        stackTrace: st,
        isMediaUpload: true,
      );
      if (stalled) {
        return const IsmChatResponseModel(
          data: '{"message":"Upload stalled"}',
          hasError: true,
          errorCode: 1000,
        );
      }
      rethrow;
    } finally {
      watchdog?.cancel();
    }
  }

  static const IsmChatResponseModel _cancelledUpload = IsmChatResponseModel(
    data: '{"message":"Upload cancelled"}',
    hasError: true,
    errorCode: uploadCancelledCode,
  );

  Future<IsmChatResponseModel> patch(
    String api, {
    required dynamic payload,
    required Map<String, String> headers,
    bool showLoader = false,
    bool showDailog = true,
  }) =>
      _send(
        'PATCH',
        api,
        headers: headers,
        showLoader: showLoader,
        logPayload: payload,
        request: (client, uri) =>
            client.patch(uri, body: jsonEncode(payload), headers: headers),
      );

  Future<IsmChatResponseModel> delete(
    String api, {
    required dynamic payload,
    required Map<String, String> headers,
    bool showLoader = false,
    bool showDailog = true,
    bool notifyInvalidate = true,
  }) =>
      _send(
        'DELETE',
        api,
        headers: headers,
        showLoader: showLoader,
        notifyInvalidate: notifyInvalidate,
        logPayload: payload,
        request: (client, uri) =>
            client.delete(uri, body: jsonEncode(payload), headers: headers),
      );

  /// Single path for every verb: debug log (secrets masked), loader, timing,
  /// timeout, and one `api_result` event per call through
  /// [IsmChatConfig.onEvent].
  ///
  /// Events carry the URL path only. Presigned uploads are reported as
  /// `source: media` with endpoint `presigned_upload`, because the object
  /// key can contain file or user names.
  Future<IsmChatResponseModel> _send(
    String method,
    String api, {
    required Map<String, String> headers,
    required bool showLoader,
    required Future<http.Response> Function(http.Client client, Uri uri)
        request,
    Object? logPayload,
    bool isPresignedUpload = false,
    bool notifyInvalidate = true,
  }) async {
    if (kDebugMode) {
      final payloadLog = method == 'GET'
          ? ''
          : '\n${IsmChatLogMasker.payload(logPayload)}';
      IsmChatLog(
        'Request - $method $api $payloadLog\n'
        '${IsmChatLogMasker.headers(headers)}',
      );
    }
    final uri = Uri.parse(api);
    final endpoint = isPresignedUpload ? 'presigned_upload' : uri.path;
    if (showLoader) {
      IsmChatUtility.showLoader();
    }
    final stopwatch = Stopwatch()..start();
    try {
      final response =
          await _withClient((client) => request(client, uri)).timeout(timeout);

      if (showLoader) {
        IsmChatUtility.closeLoader();
      }
      final result = _processResponse(
        response: response,
        apiUrl: uri.toString(),
        notifyInvalidate: notifyInvalidate,
      );
      IsmChatSdkEvents.apiResponse(
        method: method,
        endpoint: endpoint,
        statusCode: response.statusCode,
        durationMs: stopwatch.elapsedMilliseconds,
        isMediaUpload: isPresignedUpload,
      );
      return result;
    } on TimeoutException catch (e, st) {
      if (showLoader) {
        IsmChatUtility.closeLoader();
      }
      // Reported through onEvent only; chatInvalidate stays non-2xx only so
      // host apps that log out / show dialogs on it behave as before.
      IsmChatSdkEvents.apiFailure(
        method: method,
        endpoint: endpoint,
        durationMs: stopwatch.elapsedMilliseconds,
        error: e,
        stackTrace: st,
        isMediaUpload: isPresignedUpload,
      );
      return const IsmChatResponseModel(
        data: '{"message":"Request timed out"}',
        hasError: true,
        errorCode: 1000,
      );
    } catch (e, st) {
      _closeLoaderOnFailure(showLoader: showLoader);
      // SocketException / ClientException / TLS → `socket`, else `exception`.
      // Marked as reported so the repository catch does not emit it again.
      IsmChatSdkEvents.apiFailure(
        method: method,
        endpoint: endpoint,
        durationMs: stopwatch.elapsedMilliseconds,
        error: e,
        stackTrace: st,
        isMediaUpload: isPresignedUpload,
      );
      rethrow;
    }
  }

  /// Offline, DNS, TLS and socket errors (`ClientException`,
  /// `SocketException`, `HandshakeException`) skipped the `closeLoader` call
  /// above, and the loader is not dismissible, so the UI stayed locked.
  ///
  /// The error is still rethrown: repositories catch it, and the send and
  /// offline-queue paths rely on "threw" meaning "never reached the server,
  /// keep it pending" (an error response means "rejected, mark failed").
  void _closeLoaderOnFailure({required bool showLoader}) {
    if (showLoader) {
      IsmChatUtility.closeLoader();
    }
  }

  IsmChatResponseModel _processResponse({
    required http.Response response,
    required String apiUrl,
    bool notifyInvalidate = true,
  }) {
    if (kDebugMode) {
      IsmChatLog.info(
        'Response - ${response.request?.method} ${response.statusCode} '
        '${response.request?.url}\n${IsmChatLogMasker.body(response.body)}',
      );
    }
    switch (response.statusCode) {
      case 204:
        return IsmChatResponseModel(
          data: '{}',
          hasError: false,
          errorCode: response.statusCode,
        );
      case 200:
      case 201:
      case 202:
      case 203:
      case 205:
      case 208:
        return IsmChatResponseModel(
          data: response.body,
          hasError: false,
          errorCode: response.statusCode,
        );
      case 400:
      case 401:
      case 404:
      case 406:
      case 409:
      case 422:
      case 500:
      case 503:
      case 522:
      default:
        final res = IsmChatResponseModel(
          data: response.body,
          hasError: true,
          errorCode: response.statusCode,
        );
        if (notifyInvalidate) {
          IsmChatConfig.chatInvalidate?.call(res, apiUrl);
        }
        return res;
    }
  }
}

/// A PUT whose body is a stream the socket pulls at its own pace, and which
/// [abortTrigger] stops mid-transfer.
class _IsmChatUploadRequest extends http.BaseRequest with http.Abortable {
  _IsmChatUploadRequest(Uri url, this._content, this.abortTrigger)
      : super('PUT', url);

  final Stream<List<int>> _content;

  @override
  final Future<void>? abortTrigger;

  @override
  http.ByteStream finalize() {
    super.finalize();
    return http.ByteStream(_content);
  }
}
