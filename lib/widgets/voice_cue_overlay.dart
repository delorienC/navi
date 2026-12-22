import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../logic/voice_control.dart';
import '../logic/voice_cue.dart';
import '../traffic_models.dart';
import 'speed_widgets.dart';
import 'tempo_sign.dart';
import 'town_sign.dart';
import 'traffic_symbols.dart';

/// Timing of the sign (layout by Susi): pops in, stands, flies to its button.
const cuePopIn = Duration(milliseconds: 200);
const cueHold = Duration(milliseconds: 1000);
const cueFlight = Duration(milliseconds: 450);

/// Reduced motion: only fades, in the middle.
const cueFade = Duration(milliseconds: 150);

/// Size of the sign in the middle: 40 % of the shorter side, 120 to 200 dp.
double cueSize(Size area) => (area.shortestSide * 0.4).clamp(120.0, 200.0);

/// The key of the action button a command ends up in.
Key cueTargetKey(CueKind kind) => ValueKey(switch (kind) {
  CueKind.limit || CueKind.liftLimit || CueKind.town || CueKind.townEnd => 'action-speed',
  CueKind.roadworks || CueKind.roadworksEnd => 'action-roadworks',
  CueKind.closure => 'action-closure',
  CueKind.jam => 'action-jam',
});

/// After an understood voice command: a big sign in the middle of the map for
/// a second, then it flies into the matching action button. Never takes
/// touches, never read out (the banner and the voice already say it).
class VoiceCueOverlay extends StatefulWidget {
  final VoiceControl mic;

  /// Width of the panel on the left (landscape); the sign centres on the map
  /// to the right of it.
  final double leftInset;

  const VoiceCueOverlay({super.key, required this.mic, this.leftInset = 0});

  @override
  State<VoiceCueOverlay> createState() => _VoiceCueOverlayState();
}

class _VoiceCueOverlayState extends State<VoiceCueOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    animationBehavior: AnimationBehavior.preserve,
  );
  VoiceCue? _shown;
  int _lastId = 0;
  Offset? _target;
  bool _reduced = false;

  @override
  void initState() {
    super.initState();
    _lastId = widget.mic.cue?.id ?? 0;
    widget.mic.addListener(_onMic);
    _ctrl.addStatusListener((s) {
      if (s == AnimationStatus.completed && mounted) {
        setState(() => _shown = null);
      }
    });
  }

  @override
  void dispose() {
    widget.mic.removeListener(_onMic);
    _ctrl.dispose();
    super.dispose();
  }

  void _onMic() {
    final cue = widget.mic.cue;
    if (cue == null || cue.id == _lastId || !widget.mic.on) {
      return;
    }
    _lastId = cue.id;
    _start(cue);
  }

  void _start(VoiceCue cue) {
    _reduced = MediaQuery.disableAnimationsOf(context);
    _target = _measureTarget(cue.kind);
    _ctrl.duration = _reduced
        ? cueFade * 2 + cueHold
        : cuePopIn + cueHold + cueFlight;
    setState(() => _shown = cue);
    _ctrl.forward(from: 0);
  }

  /// Centre of the button in this overlay's own coordinates, null if the
  /// button is not on the screen.
  Offset? _measureTarget(CueKind kind) {
    final own = context.findRenderObject();
    if (own is! RenderBox || !own.attached) return null;
    Offset? found;
    void visit(Element e) {
      if (found != null) {
        return;
      }
      if (e.widget.key == cueTargetKey(kind)) {
        final box = e.renderObject;
        if (box is RenderBox && box.attached && box.hasSize) {
          found = own.globalToLocal(
            box.localToGlobal(box.size.center(Offset.zero)),
          );
        }
        return;
      }
      e.visitChildren(visit);
    }

    // The buttons are in the same route; search from the nearest Navigator.
    (Navigator.maybeOf(context)?.context as Element? ?? context as Element)
        .visitChildren(visit);
    return found;
  }

  @override
  Widget build(BuildContext context) {
    final cue = _shown;
    if (cue == null) return const SizedBox.shrink();
    return IgnorePointer(
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (context, box) {
            final area = Size(box.maxWidth - widget.leftInset, box.maxHeight);
            final size = cueSize(area);
            final centre = Offset(
              widget.leftInset + area.width / 2,
              area.height / 2,
            );
            return AnimatedBuilder(
              animation: _ctrl,
              builder: (context, _) => _frame(cue, size, centre),
            );
          },
        ),
      ),
    );
  }

  Widget _frame(VoiceCue cue, double size, Offset centre) {
    final total = _ctrl.duration!.inMilliseconds;
    final t = _ctrl.value * total;
    var pos = centre;
    var scale = 1.0;
    var opacity = 1.0;
    if (_reduced) {
      final f = cueFade.inMilliseconds;
      opacity = t < f ? t / f : (t > total - f ? (total - t) / f : 1.0);
    } else {
      final pop = cuePopIn.inMilliseconds;
      final fly = cueFlight.inMilliseconds;
      if (t < pop) {
        final k = t / pop;
        scale = 0.6 + 0.4 * Curves.easeOutBack.transform(k);
        opacity = k.clamp(0.0, 1.0);
      } else if (t > total - fly) {
        final k = (t - (total - fly)) / fly;
        final target = _target;
        if (target != null) {
          final m = Curves.easeInOutCubic.transform(k);
          pos = Offset.lerp(centre, target, m)!;
          scale = 1 + (math.min(1.0, 36 / size) - 1) * m;
        }
        opacity = k < 0.7 ? 1.0 : (1 - (k - 0.7) / 0.3);
      }
    }
    return Stack(
      children: [
        Positioned(
          left: pos.dx - size / 2,
          top: pos.dy - size / 2,
          width: size,
          height: size,
          child: Opacity(
            opacity: opacity.clamp(0.0, 1.0),
            child: Transform.scale(scale: scale, child: _sign(cue, size)),
          ),
        ),
      ],
    );
  }

  Widget _sign(VoiceCue cue, double size) {
    final shadow = DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: const [BoxShadow(blurRadius: 12, color: Colors.black38)],
        border: Border.all(color: Colors.white, width: 3),
      ),
      child: const SizedBox.expand(),
    );
    return switch (cue.kind) {
      CueKind.limit || CueKind.liftLimit => Stack(
        fit: StackFit.expand,
        children: [
          shadow,
          Center(
            child: cue.kind == CueKind.liftLimit
                ? TempoSign(
                    sign: 0,
                    state: TempoSignState.active,
                    diameter: size - 6,
                    semanticsLabel: '',
                    onTap: () {},
                  )
                : SpeedLimitSign(kmh: cue.kmh!, size: size - 6),
          ),
        ],
      ),
      CueKind.town || CueKind.townEnd => Center(
        child: FittedBox(child: TownSign(width: size, ended: cue.kind == CueKind.townEnd)),
      ),
      CueKind.roadworks || CueKind.roadworksEnd => Opacity(
        opacity: cue.kind == CueKind.roadworksEnd ? 0.6 : 1,
        child: Stack(
          alignment: Alignment.center,
          children: [
            FittedBox(
              child: TrafficSymbol(kind: TrafficKind.roadworks, size: size),
            ),
            if (cue.kmh != null)
              Positioned(
                right: 0,
                bottom: 0,
                child: SpeedLimitSign(kmh: cue.kmh!, size: size * 0.42),
              ),
          ],
        ),
      ),
      CueKind.closure => FittedBox(
        child: TrafficSymbol(kind: TrafficKind.closure, size: size),
      ),
      CueKind.jam => FittedBox(
        child: TrafficSymbol(kind: TrafficKind.jam, size: size),
      ),
    };
  }
}
