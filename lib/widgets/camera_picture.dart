import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../logic/camera_watch.dart';
import '../services/sign_reader/camera_frame.dart';
import '../services/sign_reader/sign_arch.dart';
import '../texts_camera.dart';
import 'palette.dart';

/// The running picture of the camera, upright and as large as fits: with a frame
/// around each sign, and corners where the camera is getting sharp.
class CameraPicture extends StatelessWidget {
  final ui.Image image;

  /// Quarter turns until the picture is upright.
  final int turns;
  final List<SignMark> marks;

  /// Where the road ends, see SignArch.
  final Offset end;

  /// Where the corners are, in shares of the upright picture; null for none.
  final Offset? focus;

  /// A tap, in shares of the upright picture.
  final ValueChanged<Offset> onTap;

  const CameraPicture({
    super.key,
    required this.image,
    required this.turns,
    required this.marks,
    required this.end,
    required this.focus,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Semantics(
    label: CameraTexts.previewSemantics,
    image: true,
    onTap: () => onTap(SignArch.of(_upright.width, _upright.height).road),
    excludeSemantics: true,
    child: AspectRatio(
      aspectRatio: _upright.aspectRatio,
      child: Stack(
        fit: StackFit.expand,
        children: [
          RotatedBox(
            quarterTurns: turns,
            child: RawImage(image: image, fit: BoxFit.fill),
          ),
          // Under the frames and the corners: they stay as bright as they are.
          CustomPaint(painter: SignArchPainter(SignArch.of(_upright.width, _upright.height, end))),
          RotatedBox(
            quarterTurns: turns,
            child: CustomPaint(foregroundPainter: CameraMarksPainter(marks), child: const SizedBox.expand()),
          ),
          LayoutBuilder(
            builder: (context, room) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) => onTap(Offset(d.localPosition.dx / room.maxWidth, d.localPosition.dy / room.maxHeight)),
              child: CustomPaint(foregroundPainter: FocusPainter(focus), child: const SizedBox.expand()),
            ),
          ),
        ],
      ),
    ),
  );

  /// Width and height of the picture as it stands on the screen.
  Size get _upright => turns.isOdd
      ? Size(image.height.toDouble(), image.width.toDouble())
      : Size(image.width.toDouble(), image.height.toDouble());
}

/// Shades all but the arch in which signs are looked for, and draws the edge of the
/// free middle, which is round at the top, and a dash where the road shall end.
class SignArchPainter extends CustomPainter {
  /// In shares of the upright picture.
  final ({Rect outer, Rect gap, Offset road}) arch;
  const SignArchPainter(this.arch);

  static const shade = Color(0x8C000000); // 55 %

  static Rect _on(Rect share, Size size) => Rect.fromLTRB(
    share.left * size.width,
    share.top * size.height,
    share.right * size.width,
    share.bottom * size.height,
  );

  /// The edge of the free middle, open at the bottom.
  static Path middleEdge(Rect gap) {
    final round = Radius.elliptical(gap.width / 2, math.min(gap.width / 2, gap.height));
    return Path()
      ..moveTo(gap.left, gap.bottom)
      ..lineTo(gap.left, gap.top + round.y)
      ..arcToPoint(Offset(gap.center.dx, gap.top), radius: round)
      ..arcToPoint(Offset(gap.right, gap.top + round.y), radius: round)
      ..lineTo(gap.right, gap.bottom);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final edge = middleEdge(_on(arch.gap, size));
    final lit = Path.combine(
      PathOperation.difference,
      Path()..addRect(_on(arch.outer, size)),
      Path.from(edge)..close(),
    );
    canvas
      ..drawPath(
        Path.combine(PathOperation.difference, Path()..addRect(Offset.zero & size), lit),
        Paint()..color = shade,
      )
      ..drawPath(edge, _pen(Colors.black, 4))
      ..drawPath(edge, _pen(Colors.white, 2));
    final end = _dash(size);
    canvas
      ..drawRect(end.inflate(1), Paint()..color = Colors.black)
      ..drawRect(end, Paint()..color = Colors.white);
  }

  /// The dash: 24 x 2.
  Rect _dash(Size size) =>
      Rect.fromCenter(center: Offset(size.width * arch.road.dx, size.height * arch.road.dy), width: 24, height: 2);

  @override
  bool shouldRepaint(SignArchPainter old) => old.arch != arch;
}

Paint _pen(Color color, double width) => Paint()
  ..color = color
  ..strokeWidth = width
  ..style = PaintingStyle.stroke;

/// A frame around each sign.
class CameraMarksPainter extends CustomPainter {
  final List<SignMark> marks;
  const CameraMarksPainter(this.marks);

  @override
  void paint(Canvas canvas, Size size) {
    for (final m in marks) {
      final r = Rect.fromLTRB(
        m.at.left * size.width,
        m.at.top * size.height,
        m.at.right * size.width,
        m.at.bottom * size.height,
      ).inflate(4);
      canvas
        ..drawRect(r, _pen(Colors.black, 5))
        ..drawRect(r, _pen(Colors.white, 3));
    }
  }

  @override
  bool shouldRepaint(CameraMarksPainter old) => old.marks != marks;
}

/// The corners where the camera is getting sharp.
class FocusPainter extends CustomPainter {
  final Offset? focus;
  const FocusPainter(this.focus);

  @override
  void paint(Canvas canvas, Size size) {
    final at = focus;
    if (at == null) return;
    final c = Offset(at.dx * size.width, at.dy * size.height);
    final corners = Path();
    for (final (x, y) in const [(-1.0, -1.0), (1.0, -1.0), (-1.0, 1.0), (1.0, 1.0)]) {
      final p = c + Offset(x * 32, y * 32);
      corners
        ..moveTo(p.dx - x * 16, p.dy)
        ..lineTo(p.dx, p.dy)
        ..lineTo(p.dx, p.dy - y * 16);
    }
    canvas
      ..drawPath(corners, _pen(Colors.black, 4))
      ..drawPath(corners, _pen(warnAmber, 2));
  }

  @override
  bool shouldRepaint(FocusPainter old) => old.focus != focus;
}

/// [frame] in colour, not yet turned.
Future<ui.Image> colourPicture(CameraFrame frame) {
  final w = frame.width, h = frame.height, pixels = Uint8List(w * h * 4);
  var to = 0;
  for (var y = 0; y < h; y++) {
    final row = y * frame.yStride, half = (y >> 1) * frame.uvStride;
    for (var x = 0; x < w; x++) {
      final light = frame.y[row + x] << 10, c = half + (x >> 1) * frame.uvPixelStride;
      final u = frame.u[c] - 128, v = frame.v[c] - 128;
      pixels[to++] = _byte(light + 1436 * v);
      pixels[to++] = _byte(light - 352 * u - 731 * v);
      pixels[to++] = _byte(light + 1815 * u);
      pixels[to++] = 255;
    }
  }
  final done = Completer<ui.Image>();
  ui.decodeImageFromPixels(pixels, w, h, ui.PixelFormat.rgba8888, done.complete);
  return done.future;
}

int _byte(int v) => v < 0 ? 0 : (v > 261120 ? 255 : v >> 10);
