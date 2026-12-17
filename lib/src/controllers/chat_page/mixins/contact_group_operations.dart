part of '../chat_page_controller.dart';

// coverage:ignore-file
// Unreachable under VM tests: UI, platform plugins, or MQTT broker I/O.
/// Contact and group operations mixin for IsmChatPageController.
///
/// This mixin handles contact search, selection, group member operations,
/// and mention functionality.
mixin IsmChatPageContactGroupOperationsMixin on GetxController {
  /// Gets the controller instance.
  IsmChatPageController get _controller => this as IsmChatPageController;

  /// Searches contacts based on the provided query.
  void onContactSearch(String query) {
    if (query.trim().isEmpty) {
      _controller.contactList = _controller.searchContactList;
      _controller.isLoadingContact = false;
    } else {
      _controller.contactList = _controller.searchContactList
          .where(
            (e) {
              // displayName is nullable in flutter_contacts 2.x.
              final name = e.contact.safeDisplayName;
              final number = e.contact.phones.isEmpty
                  ? ''
                  : e.contact.phones.first.number;
              return name.didMatch(query) || number.didMatch(query);
            },
          )
          .toList();
      if (_controller.contactList.isEmpty) {
        _controller.isLoadingContact = true;
      }
    }

    _controller.commonController
        .handleSorSelectedContact(_controller.contactList);
  }

  /// Handles contact selection/deselection in the contact screen.
  void onSelectedContactTap(int index, SelectedContact contact) {
    _controller.contactList[index].isConotactSelected =
        !_controller.contactList[index].isConotactSelected;
    final checkContact = _controller.contactSelectedList
        .any((e) => e.contact.id == contact.contact.id);
    if (checkContact) {
      _controller.contactSelectedList
          .removeWhere((e) => e.contact.id == contact.contact.id);
    } else {
      _controller.contactSelectedList.add(contact);
    }
  }

  /// Sets contact list with selected contacts marked.
  void setContatWithSelectedContact() {
    var temContactList = <SelectedContact>[];
    for (final contact in _controller.searchContactList) {
      final checkContact = _controller.contactSelectedList
          .any((e) => e.contact.id == contact.contact.id);
      contact.isConotactSelected = checkContact;
      temContactList.add(contact);
    }
    _controller.contactList.clear();
    _controller.contactList = temContactList;
  }

  /// Handles group eligible user selection/deselection.
  void onGrouEligibleUserTap(int index) {
    _controller.groupEligibleUser[index].isUserSelected =
        !_controller.groupEligibleUser[index].isUserSelected;
  }

  /// Searches group members based on the provided query.
  /// Ensures the current user always appears first in the list.
  void onGroupSearch(String query) {
    // Get current user ID to ensure they appear first in the list
    final currentUserId = IsmChatConfig.communicationConfig.userConfig.userId;

    if (query.trim().isEmpty) {
      _controller.groupMembers = List.from(_controller.conversation!.members!);
    } else {
      _controller.groupMembers = _controller.conversation!.members!
          .where(
            (e) => [
              e.userName,
              e.userIdentifier,
            ].any(
              (e) => e.toLowerCase().contains(
                    query.toLowerCase(),
                  ),
            ),
          )
          .toList();
    }

    // Sort members: current user first, then others alphabetically
    _controller.groupMembers.sort((a, b) {
      // If one is the current user, it should come first
      if (a.userId == currentUserId) return -1;
      if (b.userId == currentUserId) return 1;
      // Otherwise, sort alphabetically by username
      return a.userName.toLowerCase().compareTo(b.userName.toLowerCase());
    });
  }

  /// Searches for participants to add to a group.
  void addParticipantSearch(String query) {
    if (query.trim().isEmpty) {
      // Reset to all eligible users when search is cleared
      _controller.groupEligibleUser = _controller.groupEligibleUserDuplicate;
      return;
    }

    // Use debounce to delay API call until user stops typing (matches 1-to-1 chat behavior)
    _controller.ismChatDebounce.run(() {
      // Call API with search query to get filtered results from server
      _controller.getEligibleMembers(
        conversationId: _controller.conversation?.conversationId ?? '',
        limit: 20,
        searchTag: query.trim(),
        isLoading: false,
      );
    });
  }

  /// Shows or hides the mention user list based on the input value.
  ///
  /// Candidates come from [IsmChatPageController.mentionableMembers], so a
  /// one-to-one chat offers only the opponent.
  void showMentionsUserList(String value) async {
    final members = _controller.mentionableMembers;
    final suggestions =
        members.isEmpty ? null : mentionSuggestionsForComposer(value, members);
    _controller.showMentionUserList = suggestions != null;
    _controller.mentionSuggestions = suggestions ?? [];
  }

  /// Updates the mention user in the input field.
  void updateMentionUser(String value) {
    final member = _controller.mentionableMembers.firstWhereOrNull(
      (e) => e.userName == value,
    );
    if (member != null && isCurrentChatUser(member.userId)) {
      _controller.showMentionUserList = false;
      return;
    }
    final mentionLabel = member != null
        ? mentionLabelForUser(member)
        : value.capitalizeFirst!;
    final updatedText = insertMentionIntoComposerText(
      _controller.chatInputController.text,
      mentionLabel,
    );
    _controller.showMentionUserList = false;
    _controller.chatInputController.value =
        _controller.chatInputController.value.copyWith(
      text: updatedText,
      selection: TextSelection.collapsed(
        offset: updatedText.length,
      ),
    );
  }

  /// Refreshes the `@` picker for a media caption while the user types.
  void refreshCaptionMentions(String text) {
    final members = _controller.mentionableMembers;
    final suggestions =
        members.isEmpty ? null : mentionSuggestionsForComposer(text, members);
    _controller.captionMentionSuggestions
        .assignAll(suggestions ?? const <UserDetails>[]);
  }

  /// Hides the media caption `@` picker.
  void hideCaptionMentions() => _controller.captionMentionSuggestions.clear();

  /// Inserts [member] into the caption [field] and returns the new text so the
  /// caller can store it on the picked media.
  String selectCaptionMention(TextEditingController field, UserDetails member) {
    final updatedText =
        insertMentionIntoComposerText(field.text, mentionLabelForUser(member));
    field.value = field.value.copyWith(
      text: updatedText,
      selection: TextSelection.collapsed(offset: updatedText.length),
      composing: TextRange.empty,
    );
    hideCaptionMentions();
    return updatedText;
  }

  /// Mentioned users for an outgoing media [caption], ready for the local
  /// echo; `null` when nothing in it resolves to a group member.
  List<UserDetails>? captionMentionedUsers(String caption) {
    final members = _controller.mentionableMembers;
    if (members.isEmpty || !caption.contains('@')) return null;
    final mentions = resolveComposerMentions(caption, members);
    if (mentions.isEmpty) return null;
    return mentionedUserDetailsFor(mentions, members);
  }

  /// Gets the list of mentioned users from the message data.
  ///
  /// See [resolveComposerMentions].
  Future<void> getMentionedUserList(String data) async {
    _controller.userMentionedList
      ..clear()
      ..addAll(resolveComposerMentions(data, _controller.mentionableMembers));
  }
}
