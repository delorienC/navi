import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../logic/own_limit.dart';
import '../texts.dart';
import 'breathe.dart';
import 'palette.dart';

enum TempoSignState { grey, active, blinking }

const _greyFill = Color(0xFFF1F3F4);
const _greyRing = Color(0xFFBDC1C6);
const _greyText = Color(0xFF80868B);

/// One tappable speed limit sign of the row at the bottom: grey while not
/// set, white with red ring and a blue outer ring once set by the driver,
/// amber and breathing while the map says something else.
class TempoSign extends StatefulWidget {
  /// The limit on the sign, [liftSign] for the lifting sign.
  final int sign;
  final TempoSignState state;

  /// Diameter of the sign; the tap area is the slot the sign sits in.
  final double diameter;
  final String semanticsLabel;
  final VoidCallback onTap;

  const TempoSign({
    super.key,
    required this.sign,
    required this.state,
    required this.diameter,
    required this.semanticsLabel,
    required this.onTap,
  });

  @override
  State<TempoSign> createState() => _TempoSignState();
}

class _TempoSignState extends State<TempoSign> {
  bool _down = false;

  void _set(bool down) => setState(() => _down = down);

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final set = state != TempoSignState.grey;
    final blinking = state == TempoSignState.blinking;
    return Semantics(
      button: true,
      selected: set,
      label: widget.semanticsLabel,
      excludeSemantics: true,
      onTap: widget.onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _set(true),
        onTapCancel: () => _set(false),
        onTapUp: (_) => _set(false),
        onTap: () {
          HapticFeedback.selectionClick();
          widget.onTap();
        },
        child: Center(
          child: AnimatedScale(
            scale: _down ? 0.94 : 1,
            duration: const Duration(milliseconds: 100),
            child: Breathe(
              active: blinking,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: widget.diameter,
                height: widget.diameter,
                foregroundDecoration: set && !blinking
                    ? const _OuterRing()
                    : null,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: set ? Colors.white : _greyFill,
                  boxShadow: set
                      ? const [BoxShadow(color: Color(0x33000000), blurRadius: 6, offset: Offset(0, 2))]
                      : null,
                ),
                child: _face(blinking, set),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _face(bool blinking, bool set) {
    final ring = blinking
        ? warnAmber
        : widget.sign == liftSign
            ? (set ? neutralGrey : _greyRing)
            : (set ? hazardRed : _greyRing);
    final width = widget.diameter * (set && widget.sign != liftSign ? 0.094 : 0.078);
    if (widget.sign == moreSign) {
      return Container(
        padding: EdgeInsets.all(widget.diameter * 0.14),
        decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: _greyRing, width: width)),
        child: const FittedBox(
          child: Text(Texts.moreSignLabel,
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: _greyText)),
        ),
      );
    }
    if (widget.sign == liftSign) {
      return CustomPaint(
        painter: _LiftPainter(ring: ring, ringWidth: width, bars: set ? ink : _greyRing),
      );
    }
    return Container(
      padding: EdgeInsets.all(widget.diameter * 0.17),
      decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: ring, width: width)),
      child: FittedBox(
        child: Text('${widget.sign}',
            style: TextStyle(
                fontSize: 28,
                fontWeight: set ? FontWeight.w800 : FontWeight.w700,
                color: set ? ink : _greyText)),
      ),
    );
  }
}

/// The blue ring just outside the sign: "set by me", not read from the map.
class _OuterRing extends Decoration {
  const _OuterRing();

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) => _OuterRingPainter();
}

class _OuterRingPainter extends BoxPainter {
  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final size = configuration.size;
    if (size == null) return;
    canvas.drawCircle(
      offset + size.center(Offset.zero),
      size.width / 2 + 3.5,
      Paint()
        ..color = routeBlue
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
  }
}

/// The lifting sign: three diagonal bars on a white disc, like the real sign.
class _LiftPainter extends CustomPainter {
  final Color ring;
  final double ringWidth;
  final Color bars;

  const _LiftPainter({required this.ring, required this.ringWidth, required this.bars});

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    canvas.drawCircle(
        c, r - ringWidth / 2, Paint()
          ..color = ring
          ..style = PaintingStyle.stroke
          ..strokeWidth = ringWidth);
    canvas.save();
    canvas.clipPath(Path()..addOval(Rect.fromCircle(center: c, radius: r - ringWidth)));
    final paint = Paint()
      ..color = bars
      ..strokeWidth = size.width * 0.07
      ..strokeCap = StrokeCap.butt;
    for (final shift in [-0.2, 0.0, 0.2]) {
      final o = size.width * shift;
      canvas.drawLine(Offset(c.dx - r + o, c.dy + r), Offset(c.dx + r + o, c.dy - r), paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LiftPainter old) =>
      old.ring != ring || old.ringWidth != ringWidth || old.bars != bars;
}
