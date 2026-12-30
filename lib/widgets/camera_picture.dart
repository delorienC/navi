import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../logic/camera_watch.dart';
import '../services/sign_reader/camera_frame.dart';
import '../texts_camera.dart';
import 'palette.dart';

/// The running picture of the camera, upright and as large as fits: with a frame
/// around each sign, and corners where the camera is getting sharp.
class CameraPicture extends StatelessWidget {
  final ui.Image image;

  /// Quarter turns until the picture is upright.
  final int turns;
  final List<SignMark> marks;

  /// Where the corners are, in shares of the picture; null for none.
  final Offset? focus;

  /// A tap, in shares of the picture.
  final ValueChanged<Offset> onTap;

  const CameraPicture({
    super.key,
    required this.image,
    required this.turns,
    required this.marks,
    required this.focus,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Semantics(
    label: CameraTexts.previewSemantics,
    image: true,
    onTap: () => onTap(const Offset(.5, .5)),
    excludeSemantics: true,
    child: RotatedBox(
      quarterTurns: turns,
      child: AspectRatio(
        aspectRatio: image.width / image.height,
        child: LayoutBuilder(
          builder: (context, room) => GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) => onTap(Offset(d.localPosition.dx / room.maxWidth, d.localPosition.dy / room.maxHeight)),
            child: CustomPaint(
              foregroundPainter: CameraMarksPainter(marks, focus),
              child: RawImage(image: image, fit: BoxFit.fill),
            ),
          ),
        ),
      ),
    ),
  );
}

class CameraMarksPainter extends CustomPainter {
  final List<SignMark> marks;
  final Offset? focus;
  const CameraMarksPainter(this.marks, this.focus);

  static Paint _pen(Color color, double width) => Paint()
    ..color = color
    ..strokeWidth = width
    ..style = PaintingStyle.stroke;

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
  bool shouldRepaint(CameraMarksPainter old) => old.marks != marks || old.focus != focus;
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
