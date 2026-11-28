import 'package:flutter/material.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// Shared contacts detail screen.
///
/// Uses [IsmChatThemeResolver.contactInfoFromConfig]; omit [IsmChatPageTheme.contactInfoTheme]
/// in app config for SDK defaults. Uses [Theme.of] via [IsmChatThemeResolver].
class IsmChatContactsInfoView extends StatelessWidget {
  const IsmChatContactsInfoView({super.key, required this.contacts});

  final List<IsmChatContactMetaDatModel> contacts;

  @override
  Widget build(BuildContext context) {
    final contactTheme = IsmChatThemeResolver.contactInfoFromConfig(context);
    final headerTheme = IsmChatConfig.chatTheme.chatPageHeaderTheme;
    return Scaffold(
      backgroundColor: contactTheme.scaffoldBackgroundColor,
      appBar: IsmChatAppBar(
        elevation: headerTheme?.elevation ?? 0,
        title: Text(
          IsmChatStrings.contactInfo,
          style: headerTheme?.titleStyle ?? IsmChatStyles.w600White18,
        ),
      ),
      body: SafeArea(
        child: ListView.separated(
          padding: const EdgeInsets.fromLTRB(
            IsmChatDesignTokens.gutter,
            16,
            IsmChatDesignTokens.gutter,
            24,
          ),
          itemCount: contacts.length,
          separatorBuilder: (_, __) => const SizedBox(height: 12),
          itemBuilder: (_, index) => Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: _ContactCard(
                contact: contacts[index],
                theme: contactTheme,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ContactCard extends StatelessWidget {
  const _ContactCard({required this.contact, required this.theme});

  final IsmChatContactMetaDatModel contact;
  final IsmChatContactInfoTheme theme;

  @override
  Widget build(BuildContext context) => IsmChatSectionCard(
        color: theme.cardBackgroundColor,
        dividerColor: theme.dividerColor,
        children: [
          Padding(
            padding: const EdgeInsets.all(IsmChatDesignTokens.gutter),
            child: Row(
              children: [
                IsmChatImage.profile(
                  contact.contactImageUrl ?? '',
                  name: contact.contactName,
                  isNetworkImage: false,
                  isBytes: true,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        contact.contactName ?? '',
                        style: theme.nameTextStyle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        contact.contactIdentifier ?? '',
                        style: theme.identifierTextStyle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: _ContactAction(
                    icon: Icons.sms_outlined,
                    label: IsmChatStrings.sms,
                    foreground: theme.actionIconColor,
                    background: theme.actionIconColor.withValues(alpha: .12),
                    labelStyle: theme.actionLabelTextStyle,
                    onTap: () async {
                      IsmChatUtility.toSMS(contact.contactIdentifier ?? '');
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _ContactAction(
                    icon: Icons.call_outlined,
                    label: IsmChatStrings.call,
                    foreground: theme.actionIconColor,
                    background: theme.actionIconColor.withValues(alpha: .12),
                    labelStyle: theme.actionLabelTextStyle,
                    onTap: () async {
                      IsmChatUtility.dialNumber(
                        contact.contactIdentifier ?? '',
                      );
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _ContactAction(
                    icon: Icons.person_add_alt_1_outlined,
                    label: IsmChatStrings.add,
                    foreground: theme.addButtonTextStyle.color ??
                        IsmChatDesignTokens.foregroundFor(
                          theme.addButtonBackgroundColor,
                        ),
                    background: theme.addButtonBackgroundColor,
                    labelStyle: theme.addButtonTextStyle,
                    onTap: contact.openExternalInsert,
                  ),
                ),
              ],
            ),
          ),
        ],
      );
}

/// Equal-width icon + label button in a contact card.
class _ContactAction extends StatelessWidget {
  const _ContactAction({
    required this.icon,
    required this.label,
    required this.foreground,
    required this.background,
    required this.labelStyle,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color foreground;
  final Color background;
  final TextStyle labelStyle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        child: Material(
          color: background,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, color: foreground, size: 20),
                  const SizedBox(height: 4),
                  Text(
                    label,
                    style: labelStyle.copyWith(color: foreground),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}
