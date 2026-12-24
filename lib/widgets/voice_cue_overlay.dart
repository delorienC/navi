import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../logic/voice_control.dart';
import '../logic/voice_cue.dart';
import '../traffic_models.dart';
import 'sign_column.dart';
import 'sign_icon.dart';
import 'speed_widgets.dart';
import 'tempo_sign.dart';
import 'town_sign.dart';
import 'traffic_symbols.dart';

/// Timing of the sign (layout by Susi): pops in, stands, flies to its place
/// in the list of signs.
const cuePopIn = Duration(milliseconds: 150);
const cueHold = Duration(milliseconds: 600);
const cueFlight = Duration(milliseconds: 350);

/// Reduced motion: only fades, in the middle. Also how a sign goes when the
/// list has no place for it.
const cueFade = Duration(milliseconds: 200);

/// Size of the sign in the middle: three times the former 96, but short, so
/// the map is soon seen again (a trial, Dimitrios 2026-12-24). It never takes
/// more than [cueShare] of the shorter side of the free map.
const cueSize = 288.0;
const cueShare = 0.85;

/// After an understood voice command: a very big sign in the middle of the map for
/// about half a second, then it flies to its place in the list of signs: the limit to the
/// top, a sign of the game to where it stands, the rest to the first free
/// place. Never takes touches, never read out (the banner and the voice
/// already say it).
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
  double _targetSize = 48;
  bool _measured = false;
  bool _still = false;

  @override
  void initState() {
    super.initState();
    _lastId = widget.mic.cue?.id ?? 0;
    widget.mic.addListener(_onMic);
    _ctrl.addListener(_onTick);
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
    _still = MediaQuery.disableAnimationsOf(context);
    _target = null;
    _measured = false;
    _ctrl.duration = _still ? cueFade * 2 + cueHold : cuePopIn + cueHold + cueFlight;
    setState(() => _shown = cue);
    _ctrl.forward(from: 0);
  }

  /// The target is looked up only when the flight begins: by then the list
  /// shows what the command changed.
  void _onTick() {
    final cue = _shown;
    if (cue == null || _still || _measured) return;
    if (_ctrl.value * _ctrl.duration!.inMilliseconds < (cuePopIn + cueHold).inMilliseconds) return;
    _measured = true;
    _target = _measureTarget(cue);
  }

  /// Centre of the sign's place in this overlay's own coordinates, null if the
  /// list is not to be seen or has no place.
  Offset? _measureTarget(VoiceCue cue) {
    final own = context.findRenderObject();
    if (own is! RenderBox || !own.attached) return null;
    var half = const Offset(0, 24);
    Offset? at(Element e, Offset Function(Size) point) {
      final box = e.renderObject;
      if (box is! RenderBox || !box.attached || !box.hasSize) return null;
      return own.globalToLocal(box.localToGlobal(point(box.size)));
    }

    Offset? saved, place;
    void visit(Element e) {
      final w = e.widget;
      if (w is AnimatedOpacity && w.opacity == 0) return; // under the open menu
      if (w is SignColumn) {
        _targetSize = w.size;
        half = Offset(0, w.size / 2);
      }
      switch (cue.kind) {
        case CueKind.limit || CueKind.liftLimit || CueKind.town || CueKind.townEnd:
          if (w.key == limitSlotKey) place ??= at(e, (s) => s.topCenter(half));
        case _:
          if (w is SignIcon && w.kind == cue.sign) saved ??= at(e, (s) => s.center(Offset.zero));
          if (w.key == freeSlotKey) {
            place ??= at(e, (s) => s.topCenter(half + const Offset(0, slotGap)));
          }
      }
      e.visitChildren(visit);
    }

    // The list is in the same route; search from the nearest Navigator.
    (Navigator.maybeOf(context)?.context as Element? ?? context as Element)
        .visitChildren(visit);
    return saved ?? place;
  }

  @override
  Widget build(BuildContext context) {
    final cue = _shown;
    if (cue == null) return const SizedBox.shrink();
    return IgnorePointer(
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (context, box) {
            final centre = Offset(
              widget.leftInset + (box.maxWidth - widget.leftInset) / 2,
              box.maxHeight / 2,
            );
            final size = math.min(
                cueSize, cueShare * math.min(box.maxWidth - widget.leftInset, box.maxHeight));
            return AnimatedBuilder(
              animation: _ctrl,
              builder: (context, _) => _frame(cue, centre, size),
            );
          },
        ),
      ),
    );
  }

  Widget _frame(VoiceCue cue, Offset centre, double size) {
    final total = _ctrl.duration!.inMilliseconds;
    final t = _ctrl.value * total;
    final fade = cueFade.inMilliseconds;
    var pos = centre;
    var scale = 1.0;
    var opacity = 1.0;
    if (_still) {
      opacity = t < fade ? t / fade : (t > total - fade ? (total - t) / fade : 1.0);
    } else {
      final pop = cuePopIn.inMilliseconds;
      final fly = cueFlight.inMilliseconds;
      if (t < pop) {
        final k = t / pop;
        scale = 0.6 + 0.4 * Curves.easeOutBack.transform(k);
        opacity = k;
      } else if (t > total - fly) {
        final target = _target;
        if (target != null) {
          final m = Curves.easeOutCubic.transform((t - (total - fly)) / fly);
          pos = Offset.lerp(centre, target, m)!;
          scale = 1 + (_targetSize / size - 1) * m;
        } else {
          opacity = 1 - (t - (total - fly)) / fade;
        }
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
      CueKind.sign => SignIcon(kind: cue.sign!, size: size),
    };
  }
}
