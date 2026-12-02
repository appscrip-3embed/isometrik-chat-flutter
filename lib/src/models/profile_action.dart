import 'package:flutter/widgets.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// Host-app quick action (e.g. Voice / Video call, Pay) shown on a user's
/// profile: the group user profile sheet and Contact Info.
///
/// Supplied via [IsmChatPageProperties.userProfileActionsBuilder].
class IsmChatProfileAction {
  const IsmChatProfileAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  /// Any widget ([Icon], SVG, …). Inherits the SDK action colour and size
  /// through [IconTheme] unless the widget sets its own.
  final Widget icon;

  final String label;

  /// Called on tap. From the profile sheet, the sheet is closed first.
  final VoidCallback onTap;
}
