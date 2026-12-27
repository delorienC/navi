import 'package:material_ui/material_ui.dart';

import '../logic/own_limit.dart';
import '../logic/provided_signs.dart';
import '../texts_own_marks.dart';
import 'sign_icon.dart';
import 'tempo_sign.dart';

/// A limit or sign of OpenStreetMap on the map: smaller than an own one, on a
/// white board with a dashed edge. Not tappable.
class ProvidedSignBoard extends StatelessWidget {
  static const board = 30.0, sign = 24.0;

  final ProvidedSign provided;

  const ProvidedSignBoard({super.key, required this.provided});

  static String label(ProvidedSign p) {
    final kind = p.kind, kmh = p.kmh;
    if (kind != null) return OwnMarkTexts.providedSemantics(kind.semantics);
    return kmh == liftSign ? OwnMarkTexts.providedLiftedSemantics : OwnMarkTexts.providedLimitSemantics(kmh!);
  }

  @override
  Widget build(BuildContext context) {
    final kmh = provided.kmh, kind = provided.kind;
    return Semantics(
      label: label(provided),
      excludeSemantics: true,
      child: IgnorePointer(
        child: CustomPaint(
          painter: const _BoardPainter(),
          child: SizedBox.square(
            dimension: board,
            child: Center(
              child: kind != null
                  ? SignIcon(kind: kind, size: sign)
                  : TempoSign(
                      sign: kmh!,
                      state: TempoSignState.active,
                      diameter: sign,
                      semanticsLabel: '',
                      onTap: () {},
                      provided: true,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BoardPainter extends CustomPainter {
  static const _dash = 3.0, _gap = 2.0;

  const _BoardPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final board = RRect.fromRectAndRadius((Offset.zero & size).deflate(0.75), const Radius.circular(6));
    canvas.drawRRect(board, Paint()..color = Colors.white);
    final edge = Paint()
      ..color = const Color(0xFF5F6368)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (final line in (Path()..addRRect(board)).computeMetrics()) {
      for (var at = 0.0; at < line.length; at += _dash + _gap) {
        canvas.drawPath(line.extractPath(at, at + _dash), edge);
      }
    }
  }

  @override
  bool shouldRepaint(_BoardPainter old) => false;
}
