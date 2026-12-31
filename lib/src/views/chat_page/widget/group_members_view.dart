import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// Every participant of the open group, loaded page by page. Search shows the
/// members already loaded at once and asks the server for the rest. Opened from the search icon and "See all" in
/// [IsmChatConverstaionInfoView].
class IsmChatGroupMembersView extends StatefulWidget {
  const IsmChatGroupMembersView({super.key, this.autofocusSearch = false});

  /// Open with the keyboard up, ready to search.
  final bool autofocusSearch;

  @override
  State<IsmChatGroupMembersView> createState() =>
      _IsmChatGroupMembersViewState();
}

/// Members read from the server page by page, for one search text.
class _MemberPages {
  /// Null until the first page.
  List<UserDetails>? members;
  bool loading = false;
  bool failed = false;
  bool hasMore = true;

  /// Members already read from the server, for the next page.
  int skip = 0;
}

class _IsmChatGroupMembersViewState extends State<IsmChatGroupMembersView> {
  final _page = IsmChatUtility.chatPageController;
  late final String _conversationId = _page.conversation?.conversationId ?? '';
  final _search = TextEditingController();
  final _searchDebounce = IsmChatDebounce();
  final _scroll = ScrollController();
  final _subscriptions = <StreamSubscription<void>>[];

  /// Kept here on purpose: [IsmChatPageController.groupMembers] also feeds
  /// @mentions and the leave-group admin check.
  final _all = _MemberPages();

  /// The server's matches for [_query]. Replaced when the text changes, so a
  /// late reply for older text is never shown.
  _MemberPages _matches = _MemberPages();
  String _query = '';

  _MemberPages get _shown => _query.isEmpty ? _all : _matches;

  /// Role by user id in [IsmChatPageController.groupMembers], to see changes.
  Map<String, bool> _known = const {};

  static Map<String, bool> _roles(List<UserDetails> members) =>
      {for (final m in members) m.userId: m.isAdmin};

  @override
  void initState() {
    super.initState();
    _known = _roles(_page.groupMembers);
    _scroll.addListener(_loadNearEnd);
    _subscriptions
      ..add(_page.groupMembersStream.listen(_onGroupMembers))
      ..add(
        _page.groupMemberChanges.stream
            .listen((c) => _updateMember(c.memberId, c.isAdmin)),
      );
    _load(_all);
  }

  @override
  void dispose() {
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    _searchDebounce.cancel();
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  /// The next page of [pages].
  Future<void> _load(_MemberPages pages) async {
    if (pages.loading || !pages.hasMore) return;
    pages
      ..loading = true
      ..failed = false;
    if (mounted) setState(() {});
    final page = await _page.viewModel.getConversationMembers(
      conversationId: _conversationId,
      skip: pages.skip,
      searchTag: identical(pages, _all) ? '' : _query,
    );
    if (!mounted) return;
    setState(() {
      pages.loading = false;
      if (page == null) {
        pages.failed = true;
        return;
      }
      final loaded = pages.members ?? [];
      final ids = {for (final m in loaded) m.userId};
      pages
        ..members = [...loaded, ...page.where((m) => ids.add(m.userId))]
        ..skip += page.length
        ..hasMore = page.length >= IsmChatPageRepository.membersPageLimit;
    });
    // A tall screen can have room left after a page.
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadNearEnd());
  }

  void _loadNearEnd() {
    if (!mounted || !_scroll.hasClients) return;
    final pages = _shown;
    // The first page has its own start, and after a failure only "Try again"
    // loads.
    if (pages.members == null || pages.failed) return;
    if (_scroll.position.extentAfter < 300) unawaited(_load(pages));
  }

  void _onSearch(String value) {
    final query = value.trim();
    if (query == _query) return;
    _searchDebounce.cancel();
    final matches = _MemberPages();
    // Every member is here already: nothing to ask the server.
    if (_all.members != null && !_all.hasMore) {
      matches
        ..members = []
        ..hasMore = false;
    }
    setState(() {
      _query = query;
      _matches = matches;
    });
    if (query.isNotEmpty && matches.hasMore) {
      _searchDebounce.run(
        () => _load(matches),
        duration: const Duration(milliseconds: 300),
      );
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.jumpTo(0);
      _loadNearEnd();
    });
  }

  /// Applies a role change, or a removal when [isAdmin] is null.
  void _updateMember(String memberId, bool? isAdmin) {
    for (final pages in [_all, _matches]) {
      final members = pages.members;
      if (members == null) continue;
      final index =
          members.indexWhere((m) => m.matchesConversationMember(memberId));
      if (index < 0) continue;
      setState(() {
        if (isAdmin == null) {
          pages.members = [...members]..removeAt(index);
          if (pages.skip > 0) pages.skip--;
        } else {
          pages.members = [...members]..[index] =
              members[index].copyWith(isAdmin: isAdmin);
        }
      });
    }
  }

  /// Live changes reach [IsmChatPageController.groupMembers], which can hold
  /// only part of a big group.
  void _onGroupMembers(List<UserDetails> next) {
    final before = _known;
    final now = _known = _roles(next);
    if (now.isEmpty || before.isEmpty || _all.members == null) return;
    // Same size or longer: another part of the group was loaded, nobody was
    // removed.
    if (now.length < before.length) {
      for (final id in before.keys) {
        if (!now.containsKey(id)) _updateMember(id, null);
      }
    }
    now.forEach((id, isAdmin) {
      if (before.containsKey(id) && before[id] != isAdmin) {
        _updateMember(id, isAdmin);
      }
    });
    // Someone new: on a list that is not complete yet, a later page brings them.
    if (_all.hasMore || _all.loading) return;
    final shown = {for (final m in _all.members!) m.userId};
    final added = next
        .where((m) => !before.containsKey(m.userId) && shown.add(m.userId))
        .toList();
    if (added.isEmpty) return;
    setState(() {
      _all
        ..members = [..._all.members!, ...added]
        ..skip += added.length;
    });
  }

  /// While searching: loaded members that match, then the server's other matches.
  /// Otherwise "You" first; the server decides the order of the rest.
  List<UserDetails> _rows(IsmChatPageController controller) {
    final loaded = _all.members ?? [];
    if (_query.isNotEmpty) {
      final text = _query.toLowerCase();
      final ids = <String>{};
      return [
        ...[...loaded, ...controller.groupMembers].where(
          (m) =>
              m.userName.toLowerCase().contains(text) ||
              groupMemberDisplayName(m).toLowerCase().contains(text),
        ),
        ...?_matches.members,
      ].where((m) => ids.add(m.userId)).toList();
    }
    if (loaded.isEmpty) return loaded;
    final selfId = IsmChatConfig.communicationConfig.userConfig.userId;
    final self = loaded.firstWhereOrNull((m) => m.userId == selfId) ??
        controller.groupMembers.firstWhereOrNull((m) => m.userId == selfId);
    if (self == null) return loaded;
    return [self, ...loaded.where((m) => m.userId != selfId)];
  }

  Widget _tryAgain() => TextButton(
        onPressed: () => _load(_shown),
        child: Text(IsmChatStrings.tryAgain),
      );

  /// Below the last row: the next page loading, or its failure.
  Widget _footer(IsmChatGroupInfoTheme groupTheme) => Padding(
        padding: const EdgeInsets.all(12),
        child: Center(
          child: _shown.failed
              ? Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      IsmChatStrings.membersLoadFailed,
                      style: groupTheme.listTileSubtitleTextStyle,
                    ),
                    _tryAgain(),
                  ],
                )
              : _spinner(),
        ),
      );

  Widget _spinner() => SizedBox.square(
        dimension: 24,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          color: IsmChatConfig.chatTheme.primaryColor,
        ),
      );

  @override
  Widget build(BuildContext context) => GetX<IsmChatPageController>(
        tag: IsmChat.i.chatPageTag,
        builder: (controller) {
          final groupTheme = IsmChatThemeResolver.groupInfoFromConfig(context);
          final titleStyle =
              IsmChatConfig.chatTheme.chatPageHeaderTheme?.titleStyle ??
                  IsmChatStyles.w600White18;
          final count = controller.conversation?.membersCount ?? 0;
          final found = _rows(controller);
          final pages = _shown;
          return Scaffold(
            backgroundColor: groupTheme.scaffoldBackgroundColor,
            appBar: IsmChatAppBar(
              height: IsmChatDimens.fiftyFive,
              onBack: !IsmChatResponsive.isWeb(context)
                  ? null
                  : () => IsmChatUtility
                          .conversationController.isRenderChatPageaScreen =
                      IsRenderChatPageScreen.coversationInfoView,
              title: Text(
                count > 0
                    ? '$count ${IsmChatStrings.participants}'
                    : IsmChatStrings.searchMembers,
                style: titleStyle,
              ),
            ),
            body: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _search,
                    builder: (context, value, _) {
                      return Column(
                        children: [
                          IsmChatInputField(
                            controller: _search,
                            autofocus: widget.autofocusSearch,
                            textCapitalization: TextCapitalization.none,
                            hint: IsmChatStrings.searchMembers,
                            onChanged: _onSearch,
                            padding: const EdgeInsets.all(12),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 11,
                            ),
                            borderRadius: 12,
                            fillColor: groupTheme.searchFillColor,
                            hintStyle: groupTheme.searchHintTextStyle,
                            cursorColor: IsmChatConfig.chatTheme.primaryColor,
                            style: groupTheme.inputTextStyle,
                            suffixIcon: value.text.isEmpty
                                ? Icon(
                                    Icons.search_rounded,
                                    color: groupTheme.searchIconColor,
                                  )
                                : IsmChatTapHandler(
                                    onTap: () {
                                      _search.clear();
                                      _onSearch('');
                                    },
                                    child: Icon(
                                      Icons.close_rounded,
                                      color: groupTheme.searchIconColor,
                                    ),
                                  ),
                          ),
                          Expanded(
                            child: found.isEmpty
                                ? pages.hasMore && !pages.failed
                                    ? Center(child: _spinner())
                                    : pages.failed
                                        ? IsmChatEmptyState(
                                            icon: Icons.error_outline_rounded,
                                            title: IsmChatStrings
                                                .membersLoadFailed,
                                            action: _tryAgain(),
                                          )
                                        : IsmChatEmptyState(
                                            icon: Icons.person_search_outlined,
                                            title:
                                                IsmChatStrings.noMembersFound,
                                          )
                                : ListView.separated(
                                    controller: _scroll,
                                    keyboardDismissBehavior:
                                        ScrollViewKeyboardDismissBehavior
                                            .onDrag,
                                    itemCount:
                                        found.length + (pages.hasMore ? 1 : 0),
                                    separatorBuilder: (_, __) => Divider(
                                      height: 1,
                                      thickness: 1,
                                      indent:
                                          IsmChatGroupMemberRow.dividerIndent,
                                      color: groupTheme.dividerColor,
                                    ),
                                    itemBuilder: (_, index) => index ==
                                            found.length
                                        ? _footer(groupTheme)
                                        : IsmChatGroupMemberRow(
                                            key: ValueKey(found[index].userId),
                                            member: found[index],
                                            controller: controller,
                                            groupTheme: groupTheme,
                                            fromMembersList: true,
                                          ),
                                  ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          );
        },
      );
}
