import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../logic/own_limit.dart';
import '../logic/speed_watch.dart';
import '../services/road_class.dart';
import '../services/speed_limit.dart';
import '../texts.dart';
import 'more_signs_sheet.dart';
import 'tempo_sign.dart';

/// The row of speed limit signs at the bottom, for the road class being
/// driven. The row never changes while a finger is on it.
class SpeedSignRow extends StatefulWidget {
  final SpeedWatch watch;
  final bool landscape;

  const SpeedSignRow({super.key, required this.watch, this.landscape = false});

  /// Time in which a second tap on the same sign is ignored.
  static const tapPause = Duration(milliseconds: 300);

  @override
  State<SpeedSignRow> createState() => _SpeedSignRowState();
}

class _SpeedSignRowState extends State<SpeedSignRow> {
  late RoadClass _shown = widget.watch.roadClass;
  late bool _guessed = widget.watch.roadClassGuessed;
  final _paused = <int, Timer>{};
  int _fingers = 0;
  bool _wasBlinking = false;
  String _live = '';

  @override
  void didUpdateWidget(SpeedSignRow old) {
    super.didUpdateWidget(old);
    final own = widget.watch.own;
    if (own.blinking && !_wasBlinking) {
      _live = Texts.signBlinkLive;
    } else if (_wasBlinking && !own.active) {
      _live = Texts.signFallbackLive;
    }
    _wasBlinking = own.blinking;
    if (_fingers == 0) {
      _shown = widget.watch.roadClass;
      _guessed = widget.watch.roadClassGuessed;
    }
  }

  @override
  void dispose() {
    for (final t in _paused.values) {
      t.cancel();
    }
    super.dispose();
  }

  void _fingerDown() => _fingers++;

  void _fingerUp() {
    _fingers = math.max(0, _fingers - 1);
    final w = widget.watch;
    if (_fingers == 0 && (_shown != w.roadClass || _guessed != w.roadClassGuessed)) {
      setState(() {
        _shown = w.roadClass;
        _guessed = w.roadClassGuessed;
      });
    }
  }

  void _tap(int sign) {
    if (_paused.containsKey(sign)) return;
    _paused[sign] = Timer(SpeedSignRow.tapPause, () => _paused.remove(sign));
    widget.watch.tapSign(sign);
  }

  String _road(RoadClass c) => switch (c) {
        RoadClass.urban => Texts.roadUrban,
        RoadClass.rural => Texts.roadRural,
        RoadClass.motorway => Texts.roadMotorway,
      };

  TempoSignState _stateOf(int sign) {
    final own = widget.watch.own;
    if (own.sign != sign) return TempoSignState.grey;
    return own.blinking ? TempoSignState.blinking : TempoSignState.active;
  }

  String _label(int sign, TempoSignState state) {
    final osm = widget.watch.osm;
    final osmText = osm.kind == SpeedLimitKind.value ? '${osm.kmh}' : Texts.signNoLimit;
    if (sign == liftSign) {
      return switch (state) {
        TempoSignState.grey => Texts.signLiftGrey,
        TempoSignState.active => Texts.signLiftActive,
        TempoSignState.blinking => Texts.signLiftBlinking(osmText),
      };
    }
    return switch (state) {
      TempoSignState.grey => Texts.signGrey(sign),
      TempoSignState.active => Texts.signActive(sign),
      TempoSignState.blinking => Texts.signBlinking(sign, osmText),
    };
  }

  /// The "Mehr" sign: shows the own value when it is one of the grid.
  Widget _more(double circle) {
    final own = widget.watch.own.sign;
    final picked = own != null && moreSigns.contains(own) ? own : null;
    final state = picked == null ? TempoSignState.grey : _stateOf(picked);
    final speed = picked == liftSign ? Texts.signNoLimit : '$picked';
    return TempoSign(
      key: const ValueKey('tempo-sign-more'),
      sign: picked ?? moreSign,
      diameter: circle,
      state: state,
      semanticsLabel: picked == null ? Texts.moreSignSemantics : Texts.moreSignSemanticsSet(speed),
      onTap: () => showMoreSigns(context,
          stateOf: _stateOf, labelOf: _label, onPick: _tap, landscape: widget.landscape),
    );
  }

  @override
  Widget build(BuildContext context) {
    final signs = signRow(_shown, guessed: _guessed);
    final tapHeight = widget.landscape ? 56.0 : 72.0;
    final maxCircle = widget.landscape ? 56.0 : 64.0;
    return Semantics(
      container: true,
      label: Texts.signRow(_road(_shown)),
      child: Listener(
        onPointerDown: (_) => _fingerDown(),
        onPointerUp: (_) => _fingerUp(),
        onPointerCancel: (_) => _fingerUp(),
        child: SizedBox(
          height: tapHeight,
          child: Stack(children: [
            LayoutBuilder(builder: (context, box) {
              final slot = box.maxWidth / signs.length;
              final circle = widget.landscape
                  ? math.min(maxCircle, math.max(48.0, slot - 4))
                  : math.min(maxCircle, math.max(56.0, slot - 8));
              return AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: Row(
                  key: ValueKey((_shown, _guessed)),
                  children: [
                    for (final sign in signs)
                      SizedBox(
                        width: slot,
                        height: tapHeight,
                        child: sign == moreSign
                            ? _more(circle)
                            : TempoSign(
                                key: ValueKey('tempo-sign-$sign'),
                                sign: sign,
                                diameter: circle,
                                state: _stateOf(sign),
                                semanticsLabel: _label(sign, _stateOf(sign)),
                                onTap: () => _tap(sign),
                              ),
                      ),
                  ],
                ),
              );
            }),
            Semantics(liveRegion: true, label: _live, child: const SizedBox.shrink()),
          ]),
        ),
      ),
    );
  }
}
