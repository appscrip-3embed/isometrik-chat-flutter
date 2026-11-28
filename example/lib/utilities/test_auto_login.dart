import 'dart:convert';

import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';
import 'package:isometrik_chat_flutter_example/data/network/network.dart';
import 'package:isometrik_chat_flutter_example/main.dart';
import 'package:isometrik_chat_flutter_example/models/models.dart';
import 'package:isometrik_chat_flutter_example/utilities/utilities.dart';

/// Test-mode auto-login for automated UI testing (e.g. mobile-agent-testers).
///
/// Inactive unless both values are supplied at build time:
///   `--dart-define=TEST_USER=email --dart-define=TEST_PASS=password`
///
/// Runs before [runApp], so it must not show loaders/dialogs (no context yet).
class TestAutoLogin {
  const TestAutoLogin._();

  static const String testUser = String.fromEnvironment('TEST_USER');
  static const String testPass = String.fromEnvironment('TEST_PASS');

  static bool get isEnabled => testUser.isNotEmpty && testPass.isNotEmpty;

  /// Logs in with the test credentials if no user is stored yet.
  static Future<void> run() async {
    if (!isEnabled || AppConfig.userDetail != null) return;
    try {
      final response = await ApiWrapper.post(
        Api.authenticate,
        payload: {'userIdentifier': testUser, 'password': testPass},
        headers: Utility.commonHeader(),
      );
      if (response.hasError) {
        AppLog.error('Test auto-login failed: ${response.errorCode}');
        return;
      }
      final data = jsonDecode(response.data);
      final userDetails = UserDetailsModel(
        userId: data['userId'],
        userToken: data['userToken'],
        email: testUser,
        userName: testUser,
      );
      await dbWrapper?.userDetailsBox
          .put(IsmChatStrings.user, userDetails.toJson());
      await AppConfig.getUserData();
    } catch (e, st) {
      AppLog.error('Test auto-login error $e', st);
    }
  }
}
