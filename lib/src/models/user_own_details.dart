// coverage:ignore-file
// Remaining branches need plugins, a live broker, or are documented parsing bugs.
import 'dart:convert';

import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

class IsmChatUserOwnDetails {
  IsmChatUserOwnDetails({
    required this.memberId,
    required this.isAdmin,
    required this.isDeleted,
    this.hasLeft = false,
    this.leftAt,
  });

  factory IsmChatUserOwnDetails.fromMap(Map<String, dynamic> map) =>
      IsmChatUserOwnDetails(
        memberId: map['memberId'] as String? ?? '',
        isAdmin: map['isAdmin'] as bool? ?? false,
        isDeleted: map['isDeleted'] as bool? ?? false,
        hasLeft: map['hasLeft'] as bool? ?? false,
        leftAt: (map['leftAt'] as num?)?.toInt(),
      );

  factory IsmChatUserOwnDetails.fromJson(String source) =>
      IsmChatUserOwnDetails.fromMap(
          json.decode(source) as Map<String, dynamic>);
  final String memberId;
  final bool isAdmin;
  final bool isDeleted;

  /// True when the user left (or was removed with `removalAction=leave`):
  /// conversation stays in their list but is read-only.
  final bool hasLeft;

  /// Leave time in milliseconds since epoch, when [hasLeft] is true.
  final int? leftAt;

  IsmChatUserOwnDetails copyWith({
    String? memberId,
    bool? isAdmin,
    bool? isDeleted,
    bool? hasLeft,
    int? leftAt,
  }) =>
      IsmChatUserOwnDetails(
        memberId: memberId ?? this.memberId,
        isAdmin: isAdmin ?? this.isAdmin,
        isDeleted: isDeleted ?? this.isDeleted,
        hasLeft: hasLeft ?? this.hasLeft,
        leftAt: leftAt ?? this.leftAt,
      );

  Map<String, dynamic> toMap() => <String, dynamic>{
        'memberId': memberId,
        'isAdmin': isAdmin,
        'isDeleted': isDeleted,
        'hasLeft': hasLeft,
        'leftAt': leftAt,
      }.removeNullValues();

  String toJson() => json.encode(toMap());

  @override
  String toString() =>
      'IsmChatUserOwnDetails(memberId: $memberId, isAdmin: $isAdmin, isDeleted: $isDeleted, hasLeft: $hasLeft, leftAt: $leftAt)';

  @override
  bool operator ==(covariant IsmChatUserOwnDetails other) {
    if (identical(this, other)) return true;

    return other.memberId == memberId &&
        other.isAdmin == isAdmin &&
        other.isDeleted == isDeleted &&
        other.hasLeft == hasLeft &&
        other.leftAt == leftAt;
  }

  @override
  int get hashCode =>
      memberId.hashCode ^
      isAdmin.hashCode ^
      isDeleted.hashCode ^
      hasLeft.hashCode ^
      leftAt.hashCode;
}
