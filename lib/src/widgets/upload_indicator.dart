import 'package:flutter/material.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// Upload state of an outgoing media message: a ring that fills as the file
/// goes out, around a button that cancels the upload.
///
/// While no upload runs for the message (it is being prepared, or the
/// message is being posted) it shows [fallback].
class IsmChatUploadIndicator extends StatelessWidget {
  const IsmChatUploadIndicator({
    super.key,
    required this.sentAt,
    this.size = 44,
    this.color = Colors.white,
    this.background = const Color(0x8A000000),
    this.fallback = const SizedBox.shrink(),
  });

  /// The local message's `sentAt`.
  final int sentAt;

  /// Diameter; also the tap target.
  final double size;

  /// Ring and cross.
  final Color color;

  /// Disc behind the ring, for contrast over images; null for none.
  final Color? background;

  /// Shown while no upload runs for the message.
  final Widget fallback;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: IsmChatUploads.changes,
    builder: (context, _) {
      final upload = IsmChatUploads.of(sentAt);
      if (upload == null) return fallback;
      return ValueListenableBuilder<double?>(
        valueListenable: upload.progress,
        builder: (context, progress, _) => _ring(upload, progress),
      );
    },
  );

  Widget _ring(IsmChatUpload upload, double? progress) => Semantics(
    button: true,
    label: IsmChatStrings.cancel,
    value: progress == null ? null : '${(progress * 100).round()}%',
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: upload.cancel,
      child: Container(
        width: size,
        height: size,
        padding: EdgeInsets.all(size * 0.1),
        decoration: background == null
            ? null
            : BoxDecoration(color: background, shape: BoxShape.circle),
        child: Stack(
          alignment: Alignment.center,
          fit: StackFit.expand,
          children: [
            CircularProgressIndicator(
              value: progress,
              strokeWidth: 2.5,
              color: color,
              backgroundColor: color.withValues(alpha: 0.25),
            ),
            Icon(Icons.close_rounded, size: size * 0.45, color: color),
          ],
        ),
      ),
    ),
  );
}
