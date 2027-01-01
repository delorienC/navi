import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';

import '../logic/camera_watch.dart';
import '../services/sign_reader/camera_frame.dart';
import '../services/sign_reader/sign_arch.dart';
import '../texts_camera.dart';
import 'palette.dart';

/// The running picture of the camera, upright and as large as fits: with a frame
/// around each sign, and corners where the camera is getting sharp. A tap makes it sharp
/// there, the handle is pulled to the end of the road.
class CameraPicture extends StatefulWidget {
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

  /// The handle is pulled to this place, in the same shares, and let go.
  final ValueChanged<Offset> onPull;
  final VoidCallback onLetGo;

  /// The handle is being pulled: more of the road shows.
  final bool pulling;

  const CameraPicture({
    super.key,
    required this.image,
    required this.turns,
    required this.marks,
    required this.end,
    required this.focus,
    required this.onTap,
    required this.onPull,
    required this.onLetGo,
    this.pulling = false,
  });

  @override
  State<CameraPicture> createState() => _CameraPictureState();
}

class _CameraPictureState extends State<CameraPicture> {
  /// Each step with a screen reader.
  static const _step = .05;

  /// From the finger to the handle, while it is pulled: the handle does not jump.
  Offset? _grip;

  @override
  void didUpdateWidget(CameraPicture old) {
    super.didUpdateWidget(old);
    if (old.turns != widget.turns) _letGo(); // the phone was turned
  }

  /// Gone in the middle of pulling, as when the page is laid out anew: no finger tells.
  @override
  void dispose() {
    _letGo();
    super.dispose();
  }

  void _letGo() {
    if (_grip == null) return;
    _grip = null;
    // Not while the page is being built.
    scheduleMicrotask(widget.onLetGo);
  }

  void _stepBy(double x, double y) {
    widget.onPull(_arch.road + Offset(x, y));
    widget.onLetGo();
  }

  ({Rect outer, Rect gap, Offset road}) get _arch => SignArch.of(_upright.width, _upright.height, widget.end);

  @override
  Widget build(BuildContext context) => Semantics(
    label: CameraTexts.previewSemantics,
    image: true,
    onTap: () => widget.onTap(_arch.road),
    customSemanticsActions: {
      const CustomSemanticsAction(label: CameraTexts.moveLeft): () => _stepBy(-_step, 0),
      const CustomSemanticsAction(label: CameraTexts.moveRight): () => _stepBy(_step, 0),
      const CustomSemanticsAction(label: CameraTexts.moveUp): () => _stepBy(0, -_step),
      const CustomSemanticsAction(label: CameraTexts.moveDown): () => _stepBy(0, _step),
    },
    excludeSemantics: true,
    child: AspectRatio(
      aspectRatio: _upright.aspectRatio,
      child: Stack(
        fit: StackFit.expand,
        children: [
          RotatedBox(
            quarterTurns: widget.turns,
            child: RawImage(image: widget.image, fit: BoxFit.fill),
          ),
          // Under the frames and the corners: they stay as bright as they are.
          CustomPaint(painter: SignArchPainter(_arch, pulling: widget.pulling)),
          RotatedBox(
            quarterTurns: widget.turns,
            child: CustomPaint(foregroundPainter: CameraMarksPainter(widget.marks), child: const SizedBox.expand()),
          ),
          CustomPaint(painter: RoadHandlePainter(_arch.road, pulling: widget.pulling)),
          LayoutBuilder(builder: (context, room) => _touch(room.biggest)),
        ],
      ),
    ),
  );

  Widget _touch(Size size) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    dragStartBehavior: DragStartBehavior.down,
    onTapUp: (d) => widget.onTap(_share(d.localPosition, size)),
    onPanStart: (d) {
      if (!RoadHandlePainter.reach(_arch.road, size).contains(d.localPosition)) return;
      _grip = _arch.road - _share(d.localPosition, size);
    },
    onPanUpdate: (d) {
      if (_grip case final grip?) widget.onPull(_share(d.localPosition, size) + grip);
    },
    onPanEnd: (_) => _letGo(),
    onPanCancel: _letGo,
    child: CustomPaint(foregroundPainter: FocusPainter(widget.focus), child: const SizedBox.expand()),
  );

  static Offset _share(Offset at, Size size) => Offset(at.dx / size.width, at.dy / size.height);

  /// Width and height of the picture as it stands on the screen.
  Size get _upright => widget.turns.isOdd
      ? Size(widget.image.height.toDouble(), widget.image.width.toDouble())
      : Size(widget.image.width.toDouble(), widget.image.height.toDouble());
}

/// Shades all but the arch in which signs are looked for, and draws the edge of the
/// free middle, which is round at the top.
class SignArchPainter extends CustomPainter {
  /// In shares of the upright picture.
  final ({Rect outer, Rect gap, Offset road}) arch;
  final bool pulling;
  const SignArchPainter(this.arch, {this.pulling = false});

  static const shade = Color(0x8C000000), pulled = Color(0x4D000000); // 55 and 30 %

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
        Paint()..color = pulling ? pulled : shade,
      )
      ..drawPath(edge, _pen(Colors.black, 4))
      ..drawPath(edge, _pen(Colors.white, 2));
  }

  @override
  bool shouldRepaint(SignArchPainter old) => old.arch != arch || old.pulling != pulling;
}

/// The handle at the end of the road: two bars with a gap, in which the road shows.
class RoadHandlePainter extends CustomPainter {
  /// In shares of the upright picture.
  final Offset road;
  final bool pulling;
  const RoadHandlePainter(this.road, {this.pulling = false});

  static const _gap = 16.0;

  static Offset _on(Offset road, Size size) => Offset(road.dx * size.width, road.dy * size.height);

  /// Where a finger takes it: more below, so that it does not hide the road. All of it
  /// lies in the picture.
  static Rect reach(Offset road, Size size) {
    final at = _on(road, size), low = math.min(at.dy + 48, size.height);
    return Rect.fromLTRB(at.dx - 48, low - 72, at.dx + 48, low);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final at = _on(road, size), bar = pulling ? const Size(32, 8) : const Size(28, 6);
    for (final side in const [-1, 1]) {
      final r = RRect.fromRectAndRadius(
        Rect.fromCenter(center: at + Offset(side * (_gap + bar.width) / 2, 0), width: bar.width, height: bar.height),
        Radius.circular(bar.height / 2),
      );
      canvas
        ..drawRRect(r.inflate(1.5), Paint()..color = Colors.black)
        ..drawRRect(r, Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(RoadHandlePainter old) => old.road != road || old.pulling != pulling;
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
