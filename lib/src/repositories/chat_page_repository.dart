// coverage:ignore-file
// Remaining branches need plugins, a live broker, or are documented parsing bugs.
import 'dart:convert';

import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter/src/utilities/sdk_event_emitter.dart';

/// Repository for chat page (message) operations.
///
/// This repository provides data access methods for message-related operations.
/// It abstracts the API layer, allowing controllers to work with a clean interface
/// without directly dealing with HTTP requests and responses.
///
/// **Responsibilities:**
/// - Message retrieval (from API)
/// - Message sending
/// - Message updates
/// - Message deletion
/// - Media upload
/// - Broadcast messages
///
/// **Pattern:**
/// - Uses Repository pattern to abstract data access
/// - Delegates actual API calls to [IsmChatApiWrapper]
/// - Handles error cases and returns null on failure
///
/// **Usage:**
/// ```dart
/// final repository = IsmChatPageRepository();
/// final messages = await repository.getChatMessages(
///   conversationId: 'conv123',
///   limit: 20,
/// );
/// ```
///
/// **See Also:**
/// - [MODULE_REPOSITORIES.md] - Repositories documentation
/// - [IsmChatApiWrapper] - API wrapper for HTTP calls
/// - [ARCHITECTURE.md] - Architecture documentation
class IsmChatPageRepository {
  /// Creates the repository.
  ///
  /// `apiWrapper` is optional and exists for test injection (e.g. a wrapper
  /// built with a `MockClient`). Production code uses the default.
  IsmChatPageRepository({IsmChatApiWrapper? apiWrapper})
      : _apiWrapper = apiWrapper ?? IsmChatApiWrapper();

  /// The API wrapper instance for making HTTP requests.
  ///
  /// This wrapper handles error handling, retry logic, and request/response
  /// processing. It's initialized once and reused for all API calls.
  final IsmChatApiWrapper _apiWrapper;

  /// Retrieves chat messages from the API.
  ///
  /// Fetches messages for a specific conversation with support for pagination
  /// and search functionality.
  ///
  /// **Parameters:**
  /// - `conversationId`: The ID of the conversation to retrieve messages from. (Required)
  /// - `lastMessageTimestamp`: Timestamp of the last message for pagination. Defaults to `0`.
  /// - `limit`: Maximum number of messages to retrieve. Defaults to `20`.
  /// - `skip`: Number of messages to skip (for pagination). Defaults to `0`.
  /// - `searchText`: Optional search text to filter messages. If provided, searches
  ///   messages containing this text.
  /// - `isLoading`: Whether to show loading indicator during the API call.
  ///   Defaults to `false`.
  ///
  /// **Returns:**
  /// - `Future<List<IsmChatMessageModel>?>`: List of messages, or `null` if an error occurs.
  ///
  /// **Example:**
  /// ```dart
  /// final messages = await repository.getChatMessages(
  ///   conversationId: 'conv123',
  ///   lastMessageTimestamp: 1643723400,
  ///   limit: 30,
  ///   searchText: 'hello',
  /// );
  /// ```
  ///
  /// **Note:** If `searchText` is provided, the API uses a different endpoint
  /// that supports text search. Otherwise, it uses pagination based on timestamp.
  ///
  /// **Threading (optional):**
  /// - `feedType`: sent as `feedType=main|thread|all`. `null` (the default)
  ///   sends nothing, which is the request this SDK has always made. The chat
  ///   page passes [IsmChatThreadCoordinator.timelineFeedType], so the param
  ///   only appears once [IsmChatConfig.threadsEnabled] is on.
  /// - `threadRootId`: with `feedType=thread`, returns the whole thread
  ///   (including replies-to-replies). Prefer [IsmChatThreadRepository] for
  ///   thread panels; this hook exists for host apps and search reuse.
  /// - `showStatusEvents`: sends `showStatusEvents=true` so the server also
  ///   returns status/action events (group timelines pass `true`).
  Future<List<IsmChatMessageModel>?> getChatMessages({
    required String conversationId,
    int? lastMessageTimestamp,
    int limit = 20,
    int skip = 0,
    String? searchText,
    bool isLoading = false,
    IsmChatFeedType? feedType,
    String? threadRootId,
    bool showStatusEvents = false,
  }) async {
    try {
      String? url;
      // Empty while threads are off → URLs stay identical to pre-threading.
      final threadQuery = [
        if (feedType != null) '&feedType=${feedType.queryValue}',
        if ((threadRootId ?? '').trim().isNotEmpty)
          '&threadRootId=${threadRootId!.trim()}',
        if (showStatusEvents) '&showStatusEvents=true',
      ].join();
      if (searchText != null && searchText.isNotEmpty) {
        url =
            '${IsmChatAPI.chatMessages}?conversationId=$conversationId&searchTag=${_q(searchText)}&sort=-1&limit=$limit&skip=$skip$threadQuery';
      } else {
        final timestampQuery = lastMessageTimestamp != null && lastMessageTimestamp > 0
            ? '&lastMessageTimestamp=$lastMessageTimestamp'
            : '';
        url =
            '${IsmChatAPI.chatMessages}?conversationId=$conversationId&limit=$limit&skip=$skip$timestampQuery$threadQuery';
      }
      var response = await _apiWrapper.get(url,
          headers: IsmChatUtility.tokenCommonHeader(), showLoader: isLoading);
      if (response.hasError) {
        return null;
      }
      var data = jsonDecode(response.data);

      return (data['messages'] as List)
          .map((e) => IsmChatMessageModel.fromMap(e as Map<String, dynamic>))
          .toList();
    } catch (e, st) {
      IsmChatSdkEvents.repoError(
        'getChatMessages',
        e,
        st,
        conversationId: conversationId,
      );
      IsmChatLog.error('GetChatMessages $e, $st');
      return null;
    }
  }

  Future<List<IsmChatMessageModel>?> getBroadcastMessages({
    required String groupcastId,
    required bool hideNewConversationsForSender,
    required bool sendPushForNewConversationCreated,
    required bool notifyOnCompletion,
    required bool executionFinished,
    int? lastMessageTimestamp,
    int limit = 20,
    int skip = 0,
    int sort = -1,
    bool isLoading = false,
    List<String>? ids,
    String? searchText,
    String? messageTypes,
    String? customTypes,
    String? attachmentTypes,
    String? showInConversation,
    String? parentMessageId,
  }) async {
    try {
      String? url;
      if (searchText != null && searchText.isNotEmpty) {
        url =
            '${IsmChatAPI.chatGroupCastMessages}?groupcastId=$groupcastId&searchTag=${_q(searchText)}&sort=$sort&limit=$limit&skip=$skip';
      } else {
        final timestampQuery = lastMessageTimestamp != null && lastMessageTimestamp > 0
            ? '&lastMessageTimestamp=$lastMessageTimestamp'
            : '';
        url =
            '${IsmChatAPI.chatGroupCastMessages}?groupcastId=$groupcastId&sort=$sort&limit=$limit&skip=$skip$timestampQuery';
      }
      var response = await _apiWrapper.get(url,
          headers: IsmChatUtility.tokenCommonHeader(), showLoader: isLoading);
      if (response.hasError) {
        return null;
      }
      var data = jsonDecode(response.data);

      return (data['messages'] as List)
          .map((e) => IsmChatMessageModel.fromMap(e as Map<String, dynamic>))
          .toList();
    } catch (e, st) {
      IsmChatSdkEvents.repoError('getBroadcastMessages', e, st);
      IsmChatLog.error('GetBroadcastChatMessages $e, $st');
      return null;
    }
  }

  /// Makes a group public or private (the server allows group admins only).
  Future<IsmChatResponseModel?> changeGroupType({
    required String conversationId,
    required IsmChatConversationType type,
  }) async {
    try {
      final response = await _apiWrapper.patch(
        IsmChatAPI.conversationType,
        payload: {
          'conversationId': conversationId,
          'conversationType': type.value,
          // People who join a public group can read its earlier messages. The
          // server rejects this for a private group.
          if (type == IsmChatConversationType.public) 'historyVisible': true,
        },
        headers: IsmChatUtility.tokenCommonHeader(),
      );
      return response.hasError ? null : response;
    } catch (e, st) {
      IsmChatSdkEvents.repoError(
        'changeGroupType',
        e,
        st,
        conversationId: conversationId,
      );
      IsmChatLog.error('Change group type error  $e', st);
      return null;
    }
  }

  /// change group title
  Future<IsmChatResponseModel?> changeGroupTitle({
    required String conversationTitle,
    required String conversationId,
    required bool isLoading,
  }) async {
    try {
      var payload = {
        'conversationTitle': conversationTitle,
        'conversationId': conversationId
      };
      var response = await _apiWrapper.patch(
        IsmChatAPI.conversationTitle,
        payload: payload,
        headers: IsmChatUtility.tokenCommonHeader(),
        showLoader: isLoading,
      );
      if (response.hasError) {
        return null;
      }
      return response;
    } catch (e, st) {
      IsmChatSdkEvents.repoError(
        'changeGroupTitle',
        e,
        st,
        conversationId: conversationId,
      );
      IsmChatLog.error('Change group title error  $e', st);
      return null;
    }
  }

  /// change group profile
  Future<IsmChatResponseModel?> changeGroupProfile({
    required String conversationImageUrl,
    required String conversationId,
    required bool isLoading,
  }) async {
    try {
      var payload = {
        'conversationImageUrl': conversationImageUrl,
        'conversationId': conversationId
      };
      var response = await _apiWrapper.patch(
        IsmChatAPI.conversationImage,
        payload: payload,
        headers: IsmChatUtility.tokenCommonHeader(),
        showLoader: isLoading,
      );
      if (response.hasError) {
        return null;
      }
      return response;
    } catch (e, st) {
      IsmChatSdkEvents.repoError(
        'changeGroupProfile',
        e,
        st,
        conversationId: conversationId,
      );
      IsmChatLog.error('Change group profile  $e', st);
      return null;
    }
  }

  Future<void> readMessage({
    required String conversationId,
    required String messageId,
  }) async {
    try {
      var payload = {'messageId': messageId, 'conversationId': conversationId};
      var response = await _apiWrapper.put(
        IsmChatAPI.readIndicator,
        payload: payload,
        headers: IsmChatUtility.tokenCommonHeader(),
      );
      if (response.hasError) {
        return;
      }
    } catch (e, st) {
      IsmChatSdkEvents.repoError(
        'readMessage',
        e,
        st,
        conversationId: conversationId,
        messageId: messageId,
      );
      IsmChatLog.error('Read Message $e', st);
    }
  }

  /// Add members to a conversation
  Future<IsmChatResponseModel?> addMembers(
      {required List<String> memberList,
      required String conversationId,
      bool isLoading = false}) async {
    var payload = {'members': memberList, 'conversationId': conversationId};
    try {
      var response = await _apiWrapper.put(
        IsmChatAPI.conversationMembers,
        payload: payload,
        headers: IsmChatUtility.tokenCommonHeader(),
        showLoader: isLoading,
      );
      if (response.hasError) {
        return null;
      }
      return response;
    } catch (e, st) {
      IsmChatSdkEvents.repoError(
        'addMembers',
        e,
        st,
        conversationId: conversationId,
      );
      IsmChatLog.error('Remove members $e', st);
      return null;
    }
  }

  /// Remove members from a conversation.
  ///
  /// Always `removalAction=leave`: an admin may remove someone from the group
  /// but must not delete the conversation from that user's chat list.
  Future<IsmChatResponseModel?> removeMembers(
      String conversationId, String userId, bool? isLoading) async {
    try {
      var response = await _apiWrapper.delete(
        '${IsmChatAPI.conversationMembers}?conversationId=$conversationId&members=$userId&removalAction=${IsmChatLeaveGroupMode.keepHistory.removalAction}',
        payload: null,
        headers: IsmChatUtility.tokenCommonHeader(),
        showLoader: isLoading ?? false,
      );
      if (response.hasError) {
        return null;
      }
      return response;
    } catch (e, st) {
      IsmChatSdkEvents.repoError(
        'removeMembers',
        e,
        st,
        conversationId: conversationId,
      );
      IsmChatLog.error('Remove members $e', st);
      return null;
    }
  }

  /// Get eligible members to add to a conversation
  Future<List<UserDetails>?> getEligibleMembers({
    required String conversationId,
    bool isLoading = false,
    int limit = 20,
    int skip = 0,
    String? searchTag,
  }) async {
    try {
      String? url;
      if (searchTag.isNullOrEmpty) {
        url =
            '${IsmChatAPI.eligibleMembers}?conversationId=$conversationId&sort=1&limit=$limit&skip=$skip';
      } else {
        url =
            '${IsmChatAPI.eligibleMembers}?conversationId=$conversationId&searchTag=${_q(searchTag)}&sort=1&limit=$limit&skip=$skip';
      }
      var response = await _apiWrapper.get(
        url,
        headers: IsmChatUtility.tokenCommonHeader(),
        showLoader: isLoading,
      );
      if (response.hasError) {
        return null;
      }
      var data = jsonDecode(response.data) as Map<String, dynamic>;
      var user = (data['conversationEligibleMembers'] as List)
          .map((e) => UserDetails.fromMap(e as Map<String, dynamic>))
          .toList();
      return user;
    } catch (e, st) {
      IsmChatSdkEvents.repoError(
        'getEligibleMembers',
        e,
        st,
        conversationId: conversationId,
      );
      IsmChatLog.error('Get eligible members $e', st);
      return null;
    }
  }

  /// Largest page `GET /chat/conversation/members` accepts.
  static const int membersPageLimit = 20;

  /// One page of group members, by name when [searchTag] is set.
  ///
  /// Empty when nobody matches or [skip] is past the last member; `null` when
  /// the members could not be loaded.
  Future<List<UserDetails>?> getConversationMembers({
    required String conversationId,
    int skip = 0,
    int limit = membersPageLimit,
    String? searchTag,
  }) async {
    try {
      // The server reads searchTag as a pattern: unescaped, "(" fails and "."
      // matches everyone. An empty one is rejected.
      final search = RegExp.escape(searchTag?.trim() ?? '');
      final response = await _apiWrapper.get(
        '${IsmChatAPI.conversationMembers}?conversationId=$conversationId&skip=$skip&limit=$limit${search.isEmpty ? '' : '&searchTag=${_q(search)}'}',
        headers: IsmChatUtility.tokenCommonHeader(),
        showDailog: false,
        // "No match" is a 404 here, not a problem for the host app.
        notifyInvalidate: false,
      );
      if (response.hasError) {
        // A group itself always has members.
        final isEnd = response.errorCode == 404 && (skip > 0 || search.isNotEmpty);
        return isEnd ? [] : null;
      }
      final data = jsonDecode(response.data) as Map<String, dynamic>;
      return (data['conversationMembers'] as List? ?? [])
          .map((e) => UserDetails.fromMap(e as Map<String, dynamic>))
          .toList();
    } catch (e, st) {
      IsmChatSdkEvents.repoError(
        'getConversationMembers',
        e,
        st,
        conversationId: conversationId,
      );
      IsmChatLog.error('Get conversation members $e', st);
      return null;
    }
  }

  /// Leave conversation
  Future<IsmChatResponseModel?> leaveConversation(
    String conversationId,
    bool? isLoading, {
    IsmChatLeaveGroupMode mode = IsmChatLeaveGroupMode.deleteForMe,
  }) async {
    try {
      var response = await _apiWrapper.delete(
        '${IsmChatAPI.leaveConversation}?conversationId=$conversationId&removalAction=${mode.removalAction}',
        payload: null,
        headers: IsmChatUtility.tokenCommonHeader(),
        showLoader: isLoading ?? false,
      );
      if (response.hasError) {
        return null;
      }
      return response;
    } catch (e, st) {
      IsmChatSdkEvents.repoError(
        'leaveConversation',
        e,
        st,
        conversationId: conversationId,
      );
      IsmChatLog.error('Leave conversation $e', st);
      return null;
    }
  }

  /// Make admin api
  Future<IsmChatResponseModel?> makeAdmin(
      String memberId, String conversationId, bool? isLoading) async {
    var payload = {'memberId': memberId, 'conversationId': conversationId};
    try {
      var response = await _apiWrapper.put(
        IsmChatAPI.conversationAdmin,
        payload: payload,
        headers: IsmChatUtility.tokenCommonHeader(),
        showLoader: isLoading ?? false,
      );
      if (response.hasError) {
        return null;
      }
      return response;
    } catch (e, st) {
      IsmChatSdkEvents.repoError(
        'makeAdmin',
        e,
        st,
        conversationId: conversationId,
      );
      IsmChatLog.error('Make admin $e', st);
      return null;
    }
  }

  /// Remove member as admin from a conversation
  Future<IsmChatResponseModel?> removeAdmin(
      String conversationId, String memberId, bool? isLoading) async {
    try {
      var response = await _apiWrapper.delete(
        '${IsmChatAPI.conversationAdmin}?conversationId=$conversationId&memberId=$memberId',
        payload: null,
        headers: IsmChatUtility.tokenCommonHeader(),
        showLoader: isLoading ?? false,
      );
      if (response.hasError) {
        return null;
      }
      return response;
    } catch (e, st) {
      IsmChatSdkEvents.repoError(
        'removeAdmin',
        e,
        st,
        conversationId: conversationId,
      );
      IsmChatLog.error('Remove member as admin $e', st);
      return null;
    }
  }

  Future<void> notifyTyping({
    required String conversationId,
  }) async {
    try {
      var payload = {'conversationId': conversationId};
      var response = await _apiWrapper.post(
        IsmChatAPI.typingIndicator,
        payload: payload,
        headers: IsmChatUtility.tokenCommonHeader(),
      );
      if (response.hasError) {
        return;
      }
    } catch (e, st) {
      IsmChatSdkEvents.repoError(
        'notifyTyping',
        e,
        st,
        conversationId: conversationId,
      );
      IsmChatLog.error('Typing Message $e', st);
    }
  }

  Future<ModelWrapper> getConverstaionDetails(
      {required String conversationId,
      String? ids,
      bool? includeMembers,
      int? membersSkip,
      int? membersLimit,
      bool? isLoading}) async {
    try {
      String? url;
      if (includeMembers == true) {
        url =
            '${IsmChatAPI.conversationDetails}/$conversationId?includeMembers=$includeMembers';
      } else {
        url = '${IsmChatAPI.conversationDetails}/$conversationId';
      }
      var response = await _apiWrapper.get(
        url,
        headers: IsmChatUtility.tokenCommonHeader(),
        showLoader: isLoading ?? false,
        showDailog: false,
      );

      if (response.hasError) {
        return ModelWrapper(data: null, statusCode: response.errorCode);
      }

      var data = jsonDecode(response.data) as Map<String, dynamic>;
      return ModelWrapper(
          data: IsmChatConversationModel.fromMap(
              data['conversationDetails'] as Map<String, dynamic>),
          statusCode: response.errorCode);
    } catch (e, st) {
      IsmChatSdkEvents.repoError(
        'getConverstaionDetails',
        e,
        st,
        conversationId: conversationId,
      );
      IsmChatLog.error('Chat user Details $e', st);
      return const ModelWrapper(data: null, statusCode: 1000);
    }
  }

  Future<IsmChatResponseModel?> blockUser(
      {required String opponentId, bool isLoading = false}) async {
    try {
      final payload = {'opponentId': opponentId};
      var response = await _apiWrapper.post(IsmChatAPI.blockUser,
          payload: payload,
          headers: IsmChatUtility.tokenCommonHeader(),
          showLoader: isLoading);
      if (response.hasError) {
        return null;
      }
      return response;
    } catch (e, st) {
      IsmChatSdkEvents.repoError('blockUser', e, st);
      IsmChatLog.error('Block user $e', st);
      return null;
    }
  }

  Future<List<UserDetails>?> getMessageDeliverTime({
    required String conversationId,
    required String messageId,
  }) async {
    try {
      var response = await _apiWrapper.get(
        '${IsmChatAPI.deliverStatus}?conversationId=$conversationId&messageId=$messageId',
        headers: IsmChatUtility.tokenCommonHeader(),
      );
      if (response.hasError) {
        return null;
      }
      var data = jsonDecode(response.data);

      if (data['users'] == null) {
        return null;
      }

      return (data['users'] as List<dynamic>)
          .map((e) => UserDetails.fromMap(e as Map<String, dynamic>))
          .toList();
    } catch (e, st) {
      IsmChatSdkEvents.repoError(
        'getMessageDeliverTime',
        e,
        st,
        conversationId: conversationId,
        messageId: messageId,
      );
      IsmChatLog.error('Deliver message $e', st);
      return null;
    }
  }

  Future<List<UserDetails>?> getMessageReadTime({
    required String conversationId,
    required String messageId,
  }) async {
    try {
      var response = await _apiWrapper.get(
        '${IsmChatAPI.readStatus}?conversationId=$conversationId&messageId=$messageId',
        headers: IsmChatUtility.tokenCommonHeader(),
      );
      if (response.hasError) {
        return null;
      }
      var data = jsonDecode(response.data);

      if (data['users'] == null) {
        return null;
      }

      return (data['users'] as List<dynamic>)
          .map((e) => UserDetails.fromMap(e as Map<String, dynamic>))
          .toList();
    } catch (e, st) {
      IsmChatSdkEvents.repoError(
        'getMessageReadTime',
        e,
        st,
        conversationId: conversationId,
        messageId: messageId,
      );
      IsmChatLog.error('Read message $e', st);
      return null;
    }
  }

  Future<IsmChatResponseModel?> deleteMessageForMe({
    required String conversationId,
    required String messageIds,
  }) async {
    try {
      var response = await _apiWrapper.delete(
        '${IsmChatAPI.deleteMessagesForMe}?conversationId=$conversationId&messageIds=$messageIds',
        payload: null,
        headers: IsmChatUtility.tokenCommonHeader(),
      );
      if (response.hasError) {
        return response;
      }
      return response;
    } catch (e, st) {
      IsmChatSdkEvents.repoError(
        'deleteMessageForMe',
        e,
        st,
        conversationId: conversationId,
      );
      IsmChatLog.error('Delete message $e', st);
      return null;
    }
  }

  Future<IsmChatResponseModel?> deleteMessageForEveryone({
    required String conversationId,
    required String messages,
  }) async {
    try {
      var response = await _apiWrapper.delete(
        '${IsmChatAPI.deleteMessages}?conversationId=$conversationId&messageIds=$messages&sendNotification=false',
        payload: null,
        headers: IsmChatUtility.tokenCommonHeader(),
      );
      if (response.hasError) {
        return response;
      }

      return response;
    } catch (e, st) {
      IsmChatSdkEvents.repoError(
        'deleteMessageForEveryone',
        e,
        st,
        conversationId: conversationId,
      );
      IsmChatLog.error('Delete everyone message $e', st);
      return null;
    }
  }

  Future<IsmChatResponseModel?> clearAllMessages({
    required String conversationId,
  }) async {
    try {
      var response = await _apiWrapper.delete(
        '${IsmChatAPI.chatConversationClear}?conversationId=$conversationId',
        payload: null,
        headers: IsmChatUtility.tokenCommonHeader(),
      );
      if (response.hasError) {
        return response;
      }
      return response;
    } catch (e, st) {
      IsmChatSdkEvents.repoError(
        'clearAllMessages',
        e,
        st,
        conversationId: conversationId,
      );
      IsmChatLog.error('Clear chat $e', st);
      return null;
    }
  }

  Future<void> readAllMessages({
    required String conversationId,
    required int timestamp,
  }) async {
    try {
      var payload = {
        'timestamp': timestamp,
        'conversationId': conversationId,
      };
      var response = await _apiWrapper.put(
        IsmChatAPI.readAllMessages,
        payload: payload,
        headers: IsmChatUtility.tokenCommonHeader(),
      );
      if (response.hasError) {
        return;
      }
    } catch (e, st) {
      IsmChatSdkEvents.repoError(
        'readAllMessages',
        e,
        st,
        conversationId: conversationId,
      );
      IsmChatLog.error('Read all message $e', st);
    }
  }

  Future<IsmChatResponseModel?> addReacton({required Reaction reaction}) async {
    try {
      var response = await _apiWrapper.post(
        IsmChatAPI.reacton,
        payload: reaction.toMap(),
        headers: IsmChatUtility.tokenCommonHeader(),
      );

      if (response.hasError) {
        return response;
      }
      return response;
    } catch (e, st) {
      IsmChatSdkEvents.repoError('addReacton', e, st);
      IsmChatLog.error('Add reaction  $e', st);
      return null;
    }
  }

  Future<List<UserDetails>?> getReacton({required Reaction reaction}) async {
    try {
      var response = await _apiWrapper.get(
        '${IsmChatAPI.reacton}/${reaction.reactionType.value}?conversationId=${reaction.conversationId}&messageId=${reaction.messageId}&limit=20&skip=0',
        headers: IsmChatUtility.tokenCommonHeader(),
      );
      if (response.hasError) {
        return null;
      }

      var data = jsonDecode(response.data);

      if (data['reactions'] == null) {
        return null;
      }

      return (data['reactions'] as List<dynamic>)
          .map((e) => UserDetails.fromMap(e as Map<String, dynamic>))
          .toList();
    } catch (e, st) {
      IsmChatSdkEvents.repoError('getReacton', e, st);
      IsmChatLog.error('get user reaction  $e', st);
      return null;
    }
  }

  Future<IsmChatResponseModel?> deleteReacton(
      {required Reaction reaction}) async {
    try {
      var response = await _apiWrapper.delete(
        '${IsmChatAPI.reacton}/${reaction.reactionType.value}?conversationId=${reaction.conversationId}&messageId=${reaction.messageId}',
        payload: null,
        headers: IsmChatUtility.tokenCommonHeader(),
      );
      if (response.hasError) {
        return null;
      }
      return response;
    } catch (e, st) {
      IsmChatSdkEvents.repoError('deleteReacton', e, st);
      IsmChatLog.error('delete reaction  $e', st);
      return null;
    }
  }

  Future<List<IsmChatPrediction>?> getLocation({
    required String latitude,
    required String longitude,
    required String query,
  }) async {
    // Only the host app's own key is used. The SDK used to fall back to a key
    // compiled into the SDK, shared by (and billed to) every integration.
    final apiKey =
        IsmChatConfig.communicationConfig.projectConfig.googleApiKey?.trim() ??
            '';
    if (apiKey.isEmpty) {
      IsmChatLog.error(
        'Nearby place search is off: set IsmChatProjectConfig.googleApiKey '
        '(a Places-enabled key restricted to your app).',
      );
      return null;
    }
    final name = query.trim();
    try {
      var response = await _apiWrapper.get(
        // Uri.https encodes the typed query (`&`, `#`, `+` broke the URL).
        Uri.https(
          'maps.googleapis.com',
          '/maps/api/place/nearbysearch/json',
          {
            'location': '$latitude,$longitude',
            if (name.isNotEmpty) 'name': name,
            'radius': name.isNotEmpty ? '1000000' : '500',
            'key': apiKey,
          },
        ).toString(),
        headers: {},
      );
      if (response.hasError) {
        return null;
      }
      var data = jsonDecode(response.data);
      var latlgn = LatLng(double.parse(latitude), double.parse(longitude));
      var predictionList = (data['results'] as List)
          .map((e) => IsmChatPrediction.fromMap(
                e as Map<String, dynamic>,
                latlng: latlgn,
              ))
          .toList()
        ..sort((a, b) => a.distance!.compareTo(b.distance!));
      return predictionList;
    } catch (e, st) {
      IsmChatSdkEvents.repoError('getLocation', e, st);
      IsmChatLog.error('Location $e', st);
      return null;
    }
  }

  Future<IsmChatResponseModel?> sendBroadcastMessage(
      {required bool showInConversation,
      required bool sendPushForNewConversationCreated,
      required bool notifyOnCompletion,
      required bool hideNewConversationsForSender,
      required String groupcastId,
      required int messageType,
      required bool encrypted,
      required String deviceId,
      required String body,
      required String notificationBody,
      required String notificationTitle,
      List<String>? searchableTags,
      String? parentMessageId,
      IsmChatMetaData? metaData,
      Map<String, dynamic>? events,
      String? customType,
      List<Map<String, dynamic>>? attachments,
      List<Map<String, dynamic>>? mentionedUsers,
      bool isLoading = false}) async {
    try {
      final fcmNotificationBody = encrypted
          ? IsmChatUtility.resolveEncryptedNotificationBody(
              notificationBody: notificationBody,
              body: body,
              conversationId: groupcastId,
            )
          : notificationBody;
      final payload = <String, dynamic>{
        'showInConversation': showInConversation,
        'sendPushForNewConversationCreated': sendPushForNewConversationCreated,
        'searchableTags': searchableTags,
        'parentMessageId': parentMessageId,
        'notifyOnCompletion': notifyOnCompletion,
        'notificationBody': fcmNotificationBody,
        'notificationTitle': notificationTitle,
        'messageType': messageType,
        'metaData': IsmChatSensitiveContentMasker.stripLocalUnmaskedFromMeta(
          metaData,
        )?.toMap(),
        'hideNewConversationsForSender': hideNewConversationsForSender,
        'groupcastId': groupcastId,
        'events': events,
        'encrypted': encrypted,
        'deviceId': deviceId,
        'customType': customType,
        'body': body,
        'attachments': attachments,
      };

      // mentionedUsers only when not empty; `@Everyone` as mentionEveryone.
      payload.addAll(ismChatMentionPayloadFields(mentionedUsers));

      var response = await _apiWrapper.post(
        IsmChatAPI.chatGroupCastMessage,
        payload: payload,
        headers: IsmChatUtility.tokenCommonHeader(),
        showLoader: isLoading,
      );
      if (response.hasError) {
        return null;
      }

      return response;
    } catch (e, st) {
      IsmChatSdkEvents.repoError('sendBroadcastMessage', e, st);
      IsmChatLog.error('Send broadcast Message $e', st);
      return null;
    }
  }

  Future<String?> createBroadcastConversation({
    bool isLoading = false,
    List<String>? searchableTags,
    Map<String, dynamic>? metaData,
    required String groupcastTitle,
    required String groupcastImageUrl,
    String? customType,
    required List<String> membersId,
  }) async {
    try {
      final members = membersId
          .map(
            (e) => {
              'newConversationTypingEvents': true,
              'newConversationReadEvents': true,
              'newConversationPushNotificationsEvents': true,
              'newConversationMetadata': {},
              'newConversationCustomType': 'Broadcast',
              'memberId': e,
            },
          )
          .toList();
      final payload = {
        'searchableTags': searchableTags,
        'metaData': metaData,
        'members': members,
        'groupcastTitle': groupcastTitle,
        'groupcastImageUrl': groupcastImageUrl,
        'customType': customType,
      };
      var response = await _apiWrapper.post(
        IsmChatAPI.chatGroupCast,
        payload: payload,
        headers: IsmChatUtility.tokenCommonHeader(),
        showLoader: isLoading,
      );
      if (response.hasError) {
        return null;
      }

      final data = jsonDecode(response.data) as Map<String, dynamic>;

      return data['groupcastId'] as String;
    } catch (e, st) {
      IsmChatSdkEvents.repoError('createBroadcastConversation', e, st);
      IsmChatLog.error('Send broadcast Message $e', st);
      return null;
    }
  }

  /// Text-body edit (`PATCH /chat/message`) — separate from [updateMessage]
  /// which only patches `metaData` (e.g. download flag).
  Future<bool> editMessageText({
    required String messageId,
    required String conversationId,
    required String body,
    required List<String> searchableTags,
    required bool isLoading,
    Map<String, dynamic>? metaData,
  }) async {
    try {
      final payload = {
        'messageId': messageId,
        'conversationId': conversationId,
        'body': body,
        'searchableTags': searchableTags,
        if (metaData != null && metaData.isNotEmpty) 'metaData': metaData,
      };

      var response = await _apiWrapper.patch(
        IsmChatAPI.sendMessage,
        payload: payload,
        headers: IsmChatUtility.tokenCommonHeader(),
        showLoader: isLoading,
      );

      return !response.hasError;
    } catch (e, st) {
      IsmChatSdkEvents.repoError(
        'editMessageText',
        e,
        st,
        conversationId: conversationId,
        messageId: messageId,
      );
      IsmChatLog.error('editMessageText $e', st);
      return false;
    }
  }

  Future<bool> updateMessage({
    required Map<String, dynamic> metaData,
    required String messageId,
    required String conversationId,
    required bool isLoading,
  }) async {
    try {
      final payload = {
        'metaData': metaData,
        'messageId': messageId,
        'conversationId': conversationId,
      };

      var response = await _apiWrapper.patch(
        IsmChatAPI.sendMessage,
        payload: payload,
        headers: IsmChatUtility.tokenCommonHeader(),
        showLoader: isLoading,
      );

      return !response.hasError;
    } catch (e, st) {
      IsmChatSdkEvents.repoError(
        'updateMessage',
        e,
        st,
        conversationId: conversationId,
        messageId: messageId,
      );
      IsmChatLog.error('updateMessage  $e', st);
      return false;
    }
  }

  Future<List<MessageStatusModel>?> getMessageForStatus({
    required String conversationId,
    required List<String> messageIds,
    required bool isLoading,
  }) async {
    try {
      var response = await _apiWrapper.get(
          '${IsmChatAPI.chatMessagesStatus}?conversationId=$conversationId&messageIds=${messageIds.join(',')}',
          headers: IsmChatUtility.tokenCommonHeader(),
          showLoader: isLoading);
      if (response.hasError) {
        return null;
      }
      var data = jsonDecode(response.data);
      return (data['messages'] as List)
          .map((e) => MessageStatusModel.fromMap(e as Map<String, dynamic>))
          .toList();
    } catch (e, st) {
      IsmChatSdkEvents.repoError(
        'getMessageForStatus',
        e,
        st,
        conversationId: conversationId,
      );
      IsmChatLog.error('getMessageForStatus $e', st);
      return null;
    }
  }
}

/// A user-typed query value for a URL: `&`, `#`, `+` and `%` in search
/// text used to corrupt the query string. Null keeps the previous `null`.
String _q(Object? value) => value == null ? 'null' : Uri.encodeComponent('$value');
