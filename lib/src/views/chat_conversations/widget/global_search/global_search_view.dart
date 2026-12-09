import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

class IsmChatGlobalSearchView extends StatefulWidget {
  const IsmChatGlobalSearchView({super.key});

  @override
  State<IsmChatGlobalSearchView> createState() =>
      _IsmChatGlobalSearchViewState();
}

class _IsmChatGlobalSearchViewState extends State<IsmChatGlobalSearchView>
    with TickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  Widget build(BuildContext context) =>
      GetBuilder<IsmChatConversationsController>(
          tag: IsmChat.i.chatListPageTag,
          builder: (controller) => Scaffold(
                backgroundColor:
                    IsmChatConfig.chatTheme.chatPageTheme?.backgroundColor ??
                        IsmChatColors.whiteColor,
                appBar: IsmChatAppBar(
                  title: Text(
                    IsmChatStrings.search,
                    style: IsmChatConfig
                            .chatTheme.chatPageHeaderTheme?.titleStyle ??
                        IsmChatStyles.w600White18,
                  ),
                ),
                body: Column(
                  mainAxisSize: MainAxisSize.max,
                  children: [
                    IsmChatInputField(
                      padding: IsmChatConfig.chatTheme.searchBarTheme?.padding,
                      border: IsmChatConfig.chatTheme.searchBarTheme?.border,
                      fillColor: IsmChatConfig
                              .chatTheme.searchBarTheme?.backgroundColor ??
                          IsmChatConfig.chatTheme.primaryColor,
                      cursorColor:
                          IsmChatConfig.chatTheme.searchBarTheme?.cursorColor,
                      controller: controller.globalSearchController,
                      style:
                          IsmChatConfig.chatTheme.searchBarTheme?.inputStyle ??
                              IsmChatStyles.w400White16,
                      hint: IsmChatStrings.globalSearch,
                      hintStyle:
                          IsmChatConfig.chatTheme.searchBarTheme?.hintStyle ??
                              IsmChatStyles.w400White16,
                      onChanged: (value) {
                        // Intentionally keep behavior lightweight here:
                        // - Each tab (Conversations / Messages / People) can decide how to
                        //   react to `globalSearchController.text`.
                        // - But we still dismiss any transient UI glitches by rebuilding.
                        controller.update();
                      },
                    ),
                    SizedBox(
                      height: IsmChatDimens.fifty,
                      child: TabBar(
                        controller: _tabController,
                        // TabBar expects [Tab] (or Material tab widgets), not bare [Text].
                        tabs: [
                          Tab(child: Text(IsmChatStrings.conversation)),
                          Tab(child: Text(IsmChatStrings.messages)),
                          Tab(child: Text(IsmChatStrings.people)),
                        ],
                      ),
                    ),
                    IsmChatDimens.boxHeight20,
                    Expanded(
                      child: TabBarView(
                        controller: _tabController,
                        children: const [
                          IsmChatConversationSearchView(
                            key: ValueKey('ism_chat_search_conversations'),
                          ),
                          IsmChatMessageSearchView(
                            key: ValueKey('ism_chat_search_messages'),
                          ),
                          IsmChatUserSearchView(
                            key: ValueKey('ism_chat_search_people'),
                          ),
                        ],
                      ),
                    )
                  ],
                ),
              ));
}
