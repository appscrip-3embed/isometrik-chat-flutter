import 'package:flutter/material.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// Shown in place of the composer after the signed-in user left a public
/// group: says so, and offers Join group.
///
/// Internal to the SDK (not exported).
class IsmChatRejoinGroupBanner extends StatefulWidget {
  const IsmChatRejoinGroupBanner({super.key, required this.conversationId});

  final String conversationId;

  /// Only with [IsmChatFeature.publicGroups], and not for someone an admin
  /// removed.
  static bool isShownFor(IsmChatConversationModel? conversation) =>
      IsmChatProperties.chatPageProperties.features.contains(
        IsmChatFeature.publicGroups,
      ) &&
      conversation?.isGroup == true &&
      (conversation?.conversationId?.isNotEmpty ?? false) &&
      conversation?.conversationType == IsmChatConversationType.public &&
      !conversation!.isCurrentUserRemovedFromGroup;

  @override
  State<IsmChatRejoinGroupBanner> createState() =>
      _IsmChatRejoinGroupBannerState();
}

class _IsmChatRejoinGroupBannerState extends State<IsmChatRejoinGroupBanner> {
  bool _joining = false;

  Future<void> _join() async {
    if (_joining) return;
    setState(() => _joining = true);
    try {
      await IsmChatUtility.chatPageController.rejoinGroup(
        widget.conversationId,
      );
    } finally {
      if (mounted) setState(() => _joining = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = IsmChatDesignTokens.of(context);
    final onAccent =
        ThemeData.estimateBrightnessForColor(tokens.accent) == Brightness.dark
        ? Colors.white
        : Colors.black;
    return Container(
      width: double.maxFinite,
      decoration: BoxDecoration(
        color: tokens.surface,
        border: Border(top: BorderSide(color: tokens.hairline)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: IsmChatDesignTokens.gutter,
            vertical: 10,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                IsmChatStrings.rejoinGroupTitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: tokens.fontFamily,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: tokens.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                IsmChatStrings.rejoinGroupBody,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: tokens.fontFamily,
                  fontSize: 13,
                  color: tokens.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: _joining ? null : _join,
                style: FilledButton.styleFrom(
                  backgroundColor: tokens.accent,
                  foregroundColor: onAccent,
                  disabledBackgroundColor: tokens.accent.withValues(alpha: 0.5),
                  disabledForegroundColor: onAccent,
                  elevation: 0,
                  minimumSize: const Size(0, 32),
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  visualDensity: VisualDensity.standard,
                  shape: const StadiumBorder(),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  textStyle: TextStyle(
                    fontFamily: tokens.fontFamily,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                child: Text(
                  _joining
                      ? IsmChatStrings.joiningGroup
                      : IsmChatStrings.joinGroup,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
