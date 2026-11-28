import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:flutter/material.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

class ImsChatShowUserReaction extends StatefulWidget {
  ImsChatShowUserReaction(
      {super.key,
      required this.reactionType,
      required this.message,
      required this.index})
      : _controller = IsmChatUtility.chatPageController;

  final IsmChatMessageModel message;
  final String reactionType;
  final int index;
  final IsmChatPageController _controller;

  @override
  State<ImsChatShowUserReaction> createState() =>
      _ImsChatShowUserReactionState();
}

class _ImsChatShowUserReactionState extends State<ImsChatShowUserReaction>
    with TickerProviderStateMixin {
  late TabController _tabController;
  late IsmChatEmoji ismChatEmoji;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
        length: (widget.message.reactions?.length ?? 0) + 1, vsync: this);

    _tabController.animateTo(widget.index + 1);

    ismChatEmoji =
        getIsmChatEmoji(reaction: widget.message.reactions![widget.index]);
  }

  IsmChatEmoji getIsmChatEmoji({required MessageReactionModel reaction}) {
    var reactionName = reaction.emojiKey;
    var reactionValue =
        IsmChatEmoji.values.firstWhere((e) => e.value == reactionName);

    return reactionValue;
  }

  List<MessageReactionModel> getAllReaction(
      List<MessageReactionModel> reactions) {
    var allReactions = <MessageReactionModel>[];
    for (var x in reactions) {
      for (var y in x.userIds) {
        allReactions
            .add(MessageReactionModel(emojiKey: x.emojiKey, userIds: [y]));
      }
    }
    return allReactions;
  }

  UserDetails _currentUserDetails() {
    final userConfig = IsmChatConfig.communicationConfig.userConfig;
    return IsmChatUtility.conversationController.userDetails ??
        UserDetails(
          userId: userConfig.userId,
          userName: userConfig.userName ?? '',
          userProfileImageUrl: userConfig.userProfile ?? '',
          userIdentifier: userConfig.userId,
        );
  }

  UserDetails? _findMemberById(String userId) {
    final members = widget._controller.conversation?.members;
    if (members == null) {
      return null;
    }
    for (final member in members) {
      if (member.userId == userId) {
        return member;
      }
    }
    return null;
  }

  UserDetails _resolveReactionUser(String userId) {
    if (userId == IsmChatConfig.communicationConfig.userConfig.userId) {
      return _currentUserDetails();
    }
    if (widget._controller.conversation?.isGroup ?? false) {
      return _findMemberById(userId) ??
          UserDetails(
            userId: userId,
            userName: '',
            userProfileImageUrl: '',
            userIdentifier: '',
          );
    }
    return widget._controller.conversation?.opponentDetails ??
        UserDetails(
          userId: userId,
          userName: widget._controller.conversation?.chatName ?? '',
          userProfileImageUrl:
              widget._controller.conversation?.profileUrl ?? '',
          userIdentifier: '',
        );
  }

  Widget _buildProfileLeading(BuildContext context, UserDetails user) {
    final acknowledge =
        IsmChatProperties.chatPageProperties.messageInfoAcknowldge;
    return acknowledge?.profileImageBuilder?.call(context, user) ??
        IsmChatImage.profile(
          acknowledge?.profileImageUrl?.call(context, user) ?? user.profileUrl,
          name: user.displayName,
          dimensions: IsmChatDimens.forty,
        );
  }

  Widget _buildUserTitle(
    BuildContext context,
    UserDetails user, {
    required bool showOwnUser,
    required TextStyle style,
  }) {
    if (showOwnUser) {
      return Text(IsmChatStrings.you, style: style);
    }
    final acknowledge =
        IsmChatProperties.chatPageProperties.messageInfoAcknowldge;
    return acknowledge?.titleBuilder?.call(context, user) ??
        Text(
          acknowledge?.title?.call(context, user) ?? user.displayName,
          style: style,
        );
  }

  Widget _buildUserSubtitle(
    UserDetails user, {
    required bool showOwnUser,
    required TextStyle style,
  }) {
    if (showOwnUser) {
      return Text(IsmChatStrings.removeReaction, style: style);
    }
    return Text(user.userName, style: style);
  }

  Widget _buildReactionUserTile({
    required BuildContext context,
    required String userId,
    required MessageReactionModel reactionEntry,
    required IsmChatReactionTheme reactionTheme,
    required Color emojiBackgroundColor,
    required bool showTrailingEmoji,
    required VoidCallback onOwnReactionTap,
  }) {
    final showOwnUser =
        userId == IsmChatConfig.communicationConfig.userConfig.userId;
    final user = _resolveReactionUser(userId);
    final reactionValue = getIsmChatEmoji(reaction: reactionEntry);
    final reaction = widget._controller.reactions
        .firstWhere((e) => e.name == reactionValue.emojiKeyword);

    return ListTile(
      contentPadding:
          const EdgeInsets.symmetric(horizontal: IsmChatDesignTokens.gutter),
      minVerticalPadding: 10,
      onTap: showOwnUser ? onOwnReactionTap : null,
      title: _buildUserTitle(
        context,
        user,
        showOwnUser: showOwnUser,
        style: reactionTheme.listTileTitleTextStyle,
      ),
      subtitle: _buildUserSubtitle(
        user,
        showOwnUser: showOwnUser,
        style: reactionTheme.listTileSubtitleTextStyle,
      ),
      leading: _buildProfileLeading(context, user),
      trailing: showTrailingEmoji
          ? SizedBox(
              height: IsmChatDimens.thirtyTwo,
              width: IsmChatDimens.thirtyTwo,
              child: _emojiCell(
                reaction,
                emojiBackgroundColor,
                boxSize: 28,
                emojiSize: 20,
              ),
            )
          : null,
    );
  }

  Widget _emojiCell(
    Emoji reaction,
    Color background, {
    required double boxSize,
    required double emojiSize,
  }) =>
      AbsorbPointer(
        child: EmojiCell.fromConfig(
          emojiBoxSize: boxSize,
          emoji: reaction,
          emojiSize: emojiSize,
          onEmojiSelected: (_, emoji) {},
          config: Config(
            categoryViewConfig: CategoryViewConfig(
              indicatorColor: IsmChatConfig.chatTheme.primaryColor!,
            ),
            emojiViewConfig: EmojiViewConfig(
              emojiSizeMax: IsmChatDimens.twentyFour,
              backgroundColor: background,
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final reactionTheme = IsmChatThemeResolver.reactionSheetFromConfig(context);
    final tokens = IsmChatDesignTokens.of(context);
    var reactionLength = widget.message.reactions?.length ?? 0;
    var allReactions = getAllReaction(widget.message.reactions!);
    final emojiBackgroundColor = reactionTheme.emojiBackgroundColor ??
        IsmChatConfig.chatTheme.backgroundColor!;
    final pillTextStyle = reactionTheme.tabLabelTextStyle;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      // Material (not a coloured Container) so row ink splashes stay visible.
      child: Material(
        color: reactionTheme.backgroundColor,
        child: SizedBox(
          height: IsmChatDimens.percentHeight(.42),
          child: SafeArea(
            top: false,
            child: Column(
              children: [
                const SizedBox(height: 8),
                Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: tokens.textTertiary.withValues(alpha: .4),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 44,
                  child: TabBar(
                    padding: const EdgeInsets.symmetric(
                      horizontal: IsmChatDesignTokens.gutter - 4,
                    ),
                    tabAlignment:
                        reactionLength > 3 ? TabAlignment.start : null,
                    controller: _tabController,
                    isScrollable: reactionLength > 3 ? true : false,
                    dividerColor: Colors.transparent,
                    indicatorSize: TabBarIndicatorSize.tab,
                    indicatorPadding: const EdgeInsets.symmetric(vertical: 4),
                    indicator: BoxDecoration(
                      color: tokens.accentSoft,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                    overlayColor:
                        const WidgetStatePropertyAll(Colors.transparent),
                    splashBorderRadius: BorderRadius.circular(18),
                    labelColor: pillTextStyle.color,
                    unselectedLabelColor: pillTextStyle.color,
                    tabs: [
                      _ReactionPill(
                        child: Text(
                          '${IsmChatStrings.all} ${allReactions.length}',
                          style: pillTextStyle,
                        ),
                      ),
                      ...List.generate(reactionLength, (index) {
                        var reactionValue = getIsmChatEmoji(
                            reaction: widget.message.reactions![index]);
                        var reaction = widget._controller.reactions.firstWhere(
                            (e) => e.name == reactionValue.emojiKeyword);
                        return _ReactionPill(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox.square(
                                dimension: 26,
                                child: _emojiCell(
                                  reaction,
                                  Colors.transparent,
                                  boxSize: 26,
                                  emojiSize: 18,
                                ),
                              ),
                              IsmChatDimens.boxWidth4,
                              Text(
                                '${widget.message.reactions?[index].userIds.length}',
                                style: reactionTheme.tabCountTextStyle,
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                Divider(height: 1, thickness: .5, color: tokens.hairline),
                Expanded(
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      ListView.builder(
                        itemCount: allReactions.length,
                        itemBuilder: (context, index) {
                          final userId = allReactions[index].userIds.first;
                          return _buildReactionUserTile(
                            context: context,
                            userId: userId,
                            reactionEntry: allReactions[index],
                            reactionTheme: reactionTheme,
                            emojiBackgroundColor: emojiBackgroundColor,
                            showTrailingEmoji: true,
                            onOwnReactionTap: () async {
                              IsmChatRoute.goBack();
                              ismChatEmoji = getIsmChatEmoji(
                                  reaction: allReactions[index]);
                              await widget._controller.deleteReacton(
                                reaction: Reaction(
                                  reactionType: ismChatEmoji,
                                  messageId: widget.message.messageId ?? '',
                                  conversationId:
                                      widget.message.conversationId ?? '',
                                ),
                              );
                            },
                          );
                        },
                      ),
                      ...List.generate(
                        reactionLength,
                        (index) => ListView(
                          children: List.generate(
                            widget.message.reactions?[index].userIds.length ??
                                0,
                            (indexUserId) {
                              final userId = widget.message.reactions?[index]
                                  .userIds[indexUserId];
                              if (userId == null) {
                                return const SizedBox.shrink();
                              }
                              return _buildReactionUserTile(
                                context: context,
                                userId: userId,
                                reactionEntry: widget.message.reactions![index],
                                reactionTheme: reactionTheme,
                                emojiBackgroundColor: emojiBackgroundColor,
                                showTrailingEmoji: false,
                                onOwnReactionTap: () async {
                                  IsmChatRoute.goBack();
                                  await widget._controller.deleteReacton(
                                    reaction: Reaction(
                                      reactionType: getIsmChatEmoji(
                                        reaction:
                                            widget.message.reactions![index],
                                      ),
                                      messageId: widget.message.messageId ?? '',
                                      conversationId:
                                          widget.message.conversationId ?? '',
                                    ),
                                  );
                                },
                              );
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Padding for one emoji filter pill in the reactions sheet.
class _ReactionPill extends StatelessWidget {
  const _ReactionPill({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Center(child: child),
      );
}
