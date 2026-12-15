import 'package:flutter/material.dart';
import 'package:isometrik_chat_flutter/isometrik_chat_flutter.dart';

/// Mobile composer geometry in logical pixels, measured from a WhatsApp iOS
/// screenshot (3x: 3 px = 1 pt). Shared by [IsmChatMessageField] and the
/// thread composer so both stay identical.
///
/// Row on a 402 pt wide phone (single line, empty field):
/// `| + 47 | field 260 | 8 | camera 44 | 2 | mic 32 | 9 |`
/// Every control is vertically centred on the field's last line.
abstract final class IsmChatComposerMetrics {
  /// Single-line field height. Also the round mic/send diameter.
  static const double fieldHeight = 32;

  /// Height of the button row: the tap targets for +, camera and mic/send.
  static const double rowHeight = 44;

  /// Space above and below the field inside [rowHeight].
  static const double fieldVerticalInset = (rowHeight - fieldHeight) / 2;

  /// Bar padding above and below the row (8 around the field in total).
  static const double barVerticalPadding = 2;

  /// + tap area: from the screen edge to the field (glyph centred at 23.5).
  static const double attachWidth = 47;

  /// + glyph box; the plus is 0.8 of it (19.2) with a 2 stroke.
  static const double attachIconSize = 24;

  /// Left padding when the + is hidden (editing, no attachments).
  static const double leadingPaddingWithoutAttach = 9;

  /// Sticker / emoji tap area inside the field, flush right: glyph centre 20
  /// from the field's right edge. The SDK sticker is ~19.5 in a 24 box.
  static const double emojiWidth = 40;
  static const double emojiIconSize = 24;

  /// Field -> camera gap, camera tap width (glyph centred 30 from the field),
  /// camera -> mic gap.
  static const double cameraLeadingGap = 8;
  static const double cameraWidth = 44;

  /// The SDK camera is 20 x 18 (21.5 x 19.5 with its 1.5 line) in a 24 box.
  static const double cameraIconSize = 24;
  static const double cameraTrailingGap = 2;

  /// Field -> mic/send gap while the camera is hidden (typing, editing).
  static const double fieldToSendGap = 8;

  /// Mic (~12 x 17 glyph) / send icon inside the round button.
  static const double sendIconSize = 20;

  /// Right padding after the round button.
  static const double trailingPadding = 9;

  /// Composer text: 16 on a 20 line, so one line + [contentPadding] = 32.
  static const double inputFontSize = 16;
  static const double inputLineHeight = 20 / 16;

  /// Text inset inside the field.
  static const EdgeInsets contentPadding =
      EdgeInsets.symmetric(horizontal: 12, vertical: 6);

  /// Corner radius: a pill at one line, soft corners when it grows.
  static const double borderRadius = fieldHeight / 2;

  /// Field border (WhatsApp light: #B2B2B2 hairline).
  static const Color lightBorderColor = Color(0xFFB2B2B2);
}

/// Fixed-size composer tap target with a centred icon and no ripple
/// (iOS style). Icons without their own color / size use [color] and
/// [iconSize].
class IsmChatComposerIconButton extends StatelessWidget {
  const IsmChatComposerIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    required this.width,
    required this.height,
    required this.iconSize,
    this.color,
    this.semanticLabel,
  });

  final Widget icon;
  final VoidCallback? onTap;
  final double width;
  final double height;
  final double iconSize;
  final Color? color;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        enabled: onTap != null,
        label: semanticLabel,
        child: IsmChatTapHandler(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: SizedBox(
            width: width,
            height: height,
            child: Center(
              child: IconTheme.merge(
                data: IconThemeData(color: color, size: iconSize),
                child: icon,
              ),
            ),
          ),
        ),
      );
}

/// Round mic / send button: a [IsmChatComposerMetrics.fieldHeight] circle,
/// centred in a [IsmChatComposerMetrics.rowHeight] tall tap target.
class IsmChatComposerRoundButton extends StatelessWidget {
  const IsmChatComposerRoundButton({
    super.key,
    required this.child,
    required this.onTap,
    this.backgroundColor,
    this.iconColor,
    this.semanticLabel,
  });

  final Widget child;
  final VoidCallback? onTap;
  final Color? backgroundColor;
  final Color? iconColor;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        enabled: onTap != null,
        label: semanticLabel,
        child: IsmChatTapHandler(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: SizedBox(
            width: IsmChatComposerMetrics.fieldHeight,
            height: IsmChatComposerMetrics.rowHeight,
            child: Center(
              child: Container(
                width: IsmChatComposerMetrics.fieldHeight,
                height: IsmChatComposerMetrics.fieldHeight,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: backgroundColor,
                ),
                child: IconTheme.merge(
                  data: IconThemeData(
                    color: iconColor,
                    size: IsmChatComposerMetrics.sendIconSize,
                  ),
                  child: child,
                ),
              ),
            ),
          ),
        ),
      );
}

// Plus glyph: Phosphor Icons (https://phosphoricons.com), used under the
// MIT License:
//
//   MIT License
//
//   Copyright (c) 2023 Phosphor Icons
//
//   Permission is hereby granted, free of charge, to any person obtaining a
//   copy of this software and associated documentation files (the
//   "Software"), to deal in the Software without restriction, including
//   without limitation the rights to use, copy, modify, merge, publish,
//   distribute, sublicense, and/or sell copies of the Software, and to
//   permit persons to whom the Software is furnished to do so, subject to
//   the following conditions:
//
//   The above copyright notice and this permission notice shall be included
//   in all copies or substantial portions of the Software.
//
//   THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS
//   OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
//   MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT.
//   IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY
//   CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT,
//   TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE
//   SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
//
// Sticker and camera glyphs: Solar icon set by 480 Design
// ("sticker-square-linear", "camera-linear"),
// https://www.figma.com/community/file/1166831539721848736 ,
// licensed under CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/).
// Changes: recolored to the theme color; sticker scaled to 0.9 with its
// line width compensated to stay 1.5.

/// Plus (Phosphor "plus", regular): 19.3 glyph, ~1.6 stroke at 24.
/// SDK default for the attachment button.
class IsmChatComposerPlusIcon extends _GlyphIcon {
  const IsmChatComposerPlusIcon({super.key})
      : super(grid: 256, scale: 25.7 / 24);

  static final _plus = _parseSvgPath(
    'M224,128a8,8,0,0,1-8,8H136v80a8,8,0,0,1-16,0V136H40a8,8,0,0,'
    '1,0-16h80V40a8,8,0,0,1,16,0v80h80A8,8,0,0,1,224,128Z',
  );

  @override
  void paintGlyph(Canvas canvas, Paint fill, Paint Function(double) stroke) =>
      canvas.drawPath(_plus, fill);
}

/// Sticker (Solar "sticker-square-linear"): rounded square with a curled
/// corner, 1.5 line like the camera. Scaled to the camera's height (~19.5)
/// with the line compensated so both icons render at the same 1.5 weight.
/// SDK default for the button inside the field.
class IsmChatComposerStickerIcon extends _GlyphIcon {
  const IsmChatComposerStickerIcon({super.key})
      : super(grid: 24, scale: _scale);

  static const double _scale = 0.9;

  static final _outline = _parseSvgPath(
    'M15 22H12C7.28595 22 4.92893 22 3.46447 20.5355C2 19.0711 2 16.714 '
    '2 12C2 7.28595 2 4.92893 3.46447 3.46447C4.92893 2 7.28595 2 12 2'
    'C16.714 2 19.0711 2 20.5355 3.46447C22 4.92893 22 7.28595 22 12V15'
    'C22 18.866 18.866 22 15 22Z',
  );
  static final _curl = _parseSvgPath(
    'M15 22C15 20.1387 15 19.2081 15.2447 18.4549C15.7393 16.9327 '
    '16.9327 15.7393 18.4549 15.2447C19.2081 15 20.1387 15 22 15',
  );

  @override
  void paintGlyph(Canvas canvas, Paint fill, Paint Function(double) stroke) {
    final line = stroke(1.5 / _scale)..strokeCap = StrokeCap.round;
    canvas
      ..drawPath(_outline, line)
      ..drawPath(_curl, line);
  }
}

/// Camera (Solar "camera-linear"): 20 x 18 rounded body, lens and flash
/// mark (1.5 line, 24 grid).
/// SDK default for the camera button beside the mic.
class IsmChatComposerCameraIcon extends _GlyphIcon {
  const IsmChatComposerCameraIcon({super.key}) : super(grid: 24);

  static final _body = _parseSvgPath(
    'M9.77778 21H14.2222C17.3433 21 18.9038 21 20.0248 20.2646'
    'C20.51 19.9462 20.9267 19.5371 21.251 19.0607C22 17.9601 22 '
    '16.4279 22 13.3636C22 10.2994 22 8.76721 21.251 7.6666'
    'C20.9267 7.19014 20.51 6.78104 20.0248 6.46268C19.3044 5.99013 '
    '18.4027 5.82123 17.022 5.76086C16.3631 5.76086 15.7959 5.27068 '
    '15.6667 4.63636C15.4728 3.68489 14.6219 3 13.6337 3H10.3663'
    'C9.37805 3 8.52715 3.68489 8.33333 4.63636C8.20412 5.27068 '
    '7.63685 5.76086 6.978 5.76086C5.59733 5.82123 4.69555 5.99013 '
    '3.97524 6.46268C3.48995 6.78104 3.07328 7.19014 2.74902 7.6666'
    'C2 8.76721 2 10.2994 2 13.3636C2 16.4279 2 17.9601 2.74902 '
    '19.0607C3.07328 19.5371 3.48995 19.9462 3.97524 20.2646'
    'C5.09624 21 6.65675 21 9.77778 21Z',
  );
  static final _flash = _parseSvgPath('M19 10H18');

  @override
  void paintGlyph(Canvas canvas, Paint fill, Paint Function(double) stroke) {
    final line = stroke(1.5)..strokeCap = StrokeCap.round;
    canvas
      ..drawCircle(const Offset(12, 13), 3, line)
      ..drawPath(_body, line)
      ..drawPath(_flash, line);
  }
}

/// Paints a vector glyph like an [Icon]: color and size from the
/// surrounding [IconTheme]. The glyph's [grid] x [grid] design space is
/// drawn at [scale] x the icon size (centred, may overflow its box), so a
/// glyph can be tuned to a measured size while the layout box stays the
/// slot size. Painted synchronously: the icon never pops in after the
/// first frame (unlike an async SVG load).
abstract class _GlyphIcon extends StatelessWidget {
  const _GlyphIcon({required this.grid, this.scale = 1, super.key});

  /// Side of the glyph's design space (viewBox), e.g. 24 or 256.
  final double grid;

  /// Drawn size relative to the icon size.
  final double scale;

  /// Paints the glyph in design-space units. [fill] is the icon color;
  /// [stroke] returns a stroke paint of that color and the given width.
  void paintGlyph(Canvas canvas, Paint fill, Paint Function(double) stroke);

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final size = theme.size ?? 24;
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _GlyphPainter(
          icon: this,
          color: theme.color ?? IsmChatColors.blackColor,
        ),
      ),
    );
  }
}

class _GlyphPainter extends CustomPainter {
  const _GlyphPainter({required this.icon, required this.color});

  final _GlyphIcon icon;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final glyph = size.shortestSide * icon.scale;
    canvas
      ..save()
      ..translate((size.width - glyph) / 2, (size.height - glyph) / 2)
      ..scale(glyph / icon.grid);
    icon.paintGlyph(
      canvas,
      Paint()..color = color,
      (width) => Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = width,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GlyphPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.icon.runtimeType != icon.runtimeType ||
      oldDelegate.icon.scale != icon.scale;
}

/// Minimal SVG path-data parser for the constant glyphs above
/// (M L H V C A Z, absolute and relative, implicit repeats).
Path _parseSvgPath(String data) {
  final tokens = RegExp(r'[A-Za-z]|-?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?')
      .allMatches(data)
      .map((m) => m.group(0)!)
      .toList();
  final path = Path();
  var i = 0;
  var command = '';
  var current = Offset.zero;
  var start = Offset.zero;

  bool isCommand(String t) => RegExp(r'^[A-Za-z]$').hasMatch(t);
  double next() => double.parse(tokens[i++]);
  Offset point(bool relative) {
    final p = Offset(next(), next());
    return relative ? current + p : p;
  }

  while (i < tokens.length) {
    if (isCommand(tokens[i])) command = tokens[i++];
    final relative = command == command.toLowerCase();
    switch (command.toUpperCase()) {
      case 'M':
        current = start = point(relative);
        path.moveTo(current.dx, current.dy);
        // Further pairs after a move are implicit line-tos.
        command = relative ? 'l' : 'L';
      case 'L':
        current = point(relative);
        path.lineTo(current.dx, current.dy);
      case 'H':
        final x = next();
        current = Offset(relative ? current.dx + x : x, current.dy);
        path.lineTo(current.dx, current.dy);
      case 'V':
        final y = next();
        current = Offset(current.dx, relative ? current.dy + y : y);
        path.lineTo(current.dx, current.dy);
      case 'C':
        final c1 = point(relative);
        final c2 = point(relative);
        final end = point(relative);
        path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, end.dx, end.dy);
        current = end;
      case 'A':
        final rx = next();
        final ry = next();
        final rotation = next();
        final largeArc = next() != 0;
        final sweep = next() != 0;
        final end = point(relative);
        path.arcToPoint(
          end,
          radius: Radius.elliptical(rx, ry),
          rotation: rotation,
          largeArc: largeArc,
          clockwise: sweep,
        );
        current = end;
      case 'Z':
        path.close();
        current = start;
      default:
        throw FormatException('Unsupported SVG path command: $command');
    }
  }
  return path;
}
