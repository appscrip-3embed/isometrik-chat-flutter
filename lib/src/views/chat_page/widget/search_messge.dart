import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// Standalone search results screen. The SDK no longer opens it: search now
/// runs inside the chat ([IsmChatPageController.startMessageSearch]).
@Deprecated(
  'Search runs inside the chat now: call '
  'IsmChatPageController.startMessageSearch(). Will be removed in a future '
  'major version.',
)
class IsmChatSearchMessgae extends StatefulWidget {
  const IsmChatSearchMessgae({super.key});

  @override
  State<IsmChatSearchMessgae> createState() => _IsmChatSearchMessgaeState();
}

class _IsmChatSearchMessgaeState extends State<IsmChatSearchMessgae> {
  final FocusNode _searchFocusNode = FocusNode();
  String _query = '';

  IsmChatPageController get _controller => IsmChatUtility.chatPageController;

  @override
  void initState() {
    super.initState();
    _controller
      ..searchMessages.clear()
      ..textEditingController.clear()
      ..canCallCurrentApi = false
      ..isSearchMessagesLoading = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _searchFocusNode.requestFocus();
      }
    });
  }

  @override
  void dispose() {
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    setState(() => _query = value);
    if (value.trim().isEmpty) {
      _controller
        ..searchMessages.clear()
        ..isSearchMessagesLoading = false;
      return;
    }
    _controller.ismChatDebounce.run(
      () => _controller.searchedMessages(value),
    );
  }

  /// Dismisses keyboard when the user scrolls results or taps outside the field.
  /// Same behavior as [IsmChatSearchConversation].
  Widget _wrapKeyboardDismissBehavior(Widget child) =>
      NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification is ScrollStartNotification) {
            IsmChatUtility.hideKeyboard();
          }
          return false;
        },
        child: GestureDetector(
          onTap: IsmChatUtility.hideKeyboard,
          behavior: HitTestBehavior.translucent,
          child: child,
        ),
      );

  TextStyle _emptyStateTextStyle(BuildContext context) {
    final theme = IsmChatThemeResolver.searchTextFieldFromConfig(context);
    final base = theme.inputTextStyle ?? IsmChatStyles.w600Black20;
    return base.copyWith(
      fontSize: IsmChatDimens.twenty,
      fontWeight: FontWeight.w600,
    );
  }

  /// Host search / composer theme → its text style (as before); SDK default →
  /// token title on the chat background.
  TextStyle? _emptyTitleStyle(BuildContext context) =>
      IsmChatThemeResolver.hasCustomSearchTextFieldTheme
          ? _emptyStateTextStyle(context)
          : null;

  Widget _buildBody(BuildContext context) => Obx(
        () {
          final messages = _controller.searchMessages;
          final isLoading = _controller.isSearchMessagesLoading;
          final emptyStyle = _emptyTitleStyle(context);

          if (_query.trim().isEmpty) {
            return _wrapKeyboardDismissBehavior(
              IsmChatEmptyState(
                icon: Icons.search_rounded,
                title: IsmChatStrings.noSearch,
                subtitle: IsmChatStrings.searchMessagesEmptyHint,
                titleStyle: emptyStyle,
              ),
            );
          }
          if (isLoading && messages.isEmpty) {
            return _wrapKeyboardDismissBehavior(
              const Center(child: IsmChatLoadingDialog()),
            );
          }
          if (messages.isEmpty) {
            return _wrapKeyboardDismissBehavior(
              IsmChatEmptyState(
                icon: Icons.search_off_rounded,
                title: IsmChatStrings.noMessageFound,
                titleStyle: emptyStyle,
              ),
            );
          }
          return _wrapKeyboardDismissBehavior(
            SafeArea(
              child: SizedBox(
                height: IsmChatDimens.percentHeight(1),
                width: IsmChatDimens.percentWidth(1),
                child: Stack(
                  children: [
                    Align(
                      alignment: Alignment.topCenter,
                      child: ListView.builder(
                        controller: _controller.searchMessageScrollController,
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        scrollDirection: Axis.vertical,
                        shrinkWrap: true,
                        reverse: true,
                        padding: IsmChatDimens.edgeInsets4_8,
                        addAutomaticKeepAlives: true,
                        itemCount: messages.length,
                        itemBuilder: (_, index) => IsmChatMessage(
                          index,
                          messages[index],
                          isFromSearchMessage: true,
                          isIgnorTap: true,
                        ),
                      ),
                    ),
                    if (isLoading)
                      Align(
                        alignment: Alignment.topCenter,
                        child: Padding(
                          padding: IsmChatDimens.edgeInsets8,
                          child: const IsmChatLoadingDialog(),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      );

  @override
  Widget build(BuildContext context) {
    final searchFieldTheme =
        IsmChatThemeResolver.searchTextFieldFromConfig(context);
    final tokens = IsmChatDesignTokens.of(context);
    final headerTheme = IsmChatConfig.chatTheme.chatPageHeaderTheme;
    final hostField = IsmChatThemeResolver.hasCustomSearchTextFieldTheme;

    // Host search / composer theme → field exactly as before. SDK default →
    // translucent pill that reads on the header colour.
    final barColor = headerTheme?.backgroundColor ??
        IsmChatConfig.chatTheme.primaryColor ??
        tokens.accent;
    final onBar =
        headerTheme?.iconColor ?? IsmChatDesignTokens.foregroundFor(barColor);
    final inputStyle = hostField
        ? searchFieldTheme.inputTextStyle ?? IsmChatStyles.w600White16
        : tokens.body.copyWith(color: onBar);
    final hintStyle = hostField
        ? searchFieldTheme.hintTextStyle ?? inputStyle
        : tokens.body.copyWith(color: onBar.withValues(alpha: .7));

    return Scaffold(
      resizeToAvoidBottomInset: false,
      // Same fallback as the chat page in light mode; dark canvas in dark
      // mode so results / empty states stay readable.
      backgroundColor: IsmChatConfig.chatTheme.chatPageTheme?.backgroundColor ??
          (tokens.isDark ? tokens.canvas : IsmChatColors.whiteColor),
      appBar: IsmChatAppBar(
        height: IsmChatDimens.fiftyFive,
        onBack: !IsmChatResponsive.isWeb(context)
            ? null
            : () {
                Get.find<IsmChatConversationsController>(
                        tag: IsmChat.i.chatListPageTag)
                    .isRenderChatPageaScreen = IsRenderChatPageScreen.none;
              },
        backIcon: Icons.close_rounded,
        title: IsmChatInputField(
          fillColor: hostField
              ? searchFieldTheme.backgroundColor ??
                  IsmChatConfig.chatTheme.primaryColor
              : onBar.withValues(alpha: .16),
          autofocus: false,
          focusNode: _searchFocusNode,
          hint: IsmChatStrings.searchMessagesHint,
          hintStyle: hintStyle,
          cursorColor: hostField
              ? searchFieldTheme.cursorColor ?? IsmChatColors.whiteColor
              : onBar,
          borderRadius: hostField ? null : 12,
          contentPadding: hostField
              ? null
              : const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          style: inputStyle,
          controller: _controller.textEditingController,
          onChanged: _onSearchChanged,
          onTapOutside: (_) => IsmChatUtility.hideKeyboard(),
          onFieldSubmitted: (_) => IsmChatUtility.hideKeyboard(),
        ),
      ),
      body: _buildBody(context),
    );
  }
}
