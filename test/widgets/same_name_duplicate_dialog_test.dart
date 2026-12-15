import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

import '../helpers/fake_api.dart';
import '../helpers/test_bootstrap.dart';

/// The "File already in storage" dialog shown when an upload is a duplicate
/// (storage quota on).
void main() {
  void enableQuota() {
    final controller = Get.isRegistered<IsmChatStorageQuotaController>()
        ? Get.find<IsmChatStorageQuotaController>()
        : Get.put<IsmChatStorageQuotaController>(
            IsmChatStorageQuotaController(
              IsmChatStorageQuotaViewModel(
                IsmChatStorageQuotaRepository(
                  apiWrapper: FakeChatApi().wrapper(),
                ),
              ),
            ),
            permanent: true,
          );
    controller.usage = const IsmChatStorageUsageModel(
      quotaEnabled: true,
      canUpload: true,
      usedBytes: 60,
      quotaBytes: 100,
      remainingBytes: 40,
    );
  }

  chatTestWidgets('Cancel closes the dialog and cancels the upload', (
    tester,
    ctx,
  ) async {
    enableQuota();
    await pumpChatHost(tester);

    var putCount = 0;
    final result = IsmChatSameNameAttachmentUpload.resolveAndUpload(
      fileBytes: 10,
      isThumbnailPresign: false,
      presign: ({required bool forceUpload}) async => PresignedUrlModel(
        duplicate: true,
        mediaUrl: 'https://cdn.test/older.jpg',
        mediaId: 'mid',
      ),
      putBytes: (_, _) async {
        putCount++;
        return 200;
      },
      mediaBytes: Uint8List(10),
    );
    await tester.pumpAndSettle();
    expect(find.text(IsmChatStrings.sameNameUploadTitle), findsOneWidget);

    await tester.tap(find.text(IsmChatStrings.cancel));
    await tester.pumpAndSettle();

    expect(find.text(IsmChatStrings.sameNameUploadTitle), findsNothing);
    final outcome = await result;
    expect(outcome?.cancelled, isTrue);
    expect(putCount, 0);
  });
}
