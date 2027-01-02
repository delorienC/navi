import 'package:material_ui/material_ui.dart';

import '../logic/voice_cue.dart';
import '../traffic_models.dart';
import 'sign_icon.dart';
import 'speed_widgets.dart';
import 'tempo_sign.dart';
import 'town_sign.dart';
import 'traffic_symbols.dart';

/// The picture of an input: the sign itself, [size] wide.
class CueSign extends StatelessWidget {
  final VoiceCue cue;
  final double size;
  const CueSign(this.cue, this.size, {super.key});

  @override
  Widget build(BuildContext context) {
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
                ? TempoSign(sign: 0, state: TempoSignState.active, diameter: size - 6, semanticsLabel: '', onTap: () {})
                : SpeedLimitSign(kmh: cue.kmh!, size: size - 6),
          ),
        ],
      ),
      CueKind.town || CueKind.townEnd => Center(
        child: FittedBox(
          child: TownSign(width: size, ended: cue.kind == CueKind.townEnd),
        ),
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
