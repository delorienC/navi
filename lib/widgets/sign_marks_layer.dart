import 'package:flutter_map/flutter_map.dart';
import 'package:material_ui/material_ui.dart';

import '../logic/game/road_sign.dart';
import '../logic/game/sign_kind.dart';
import 'sign_icon.dart';

/// Size of a sign of the game on the map and of a second one of the same place.
const signMarkSize = 32.0;
const _badgeSize = 16.0;

/// Signs closer than this (dp) on the screen share one place.
const signMarkGap = 36.0;

/// Most places on the map at once.
const maxSignMarks = 60;

typedef SignMark = ({RoadSign sign, SignKind? second});

/// What fits on the screen: the newest sign of a place, or the traffic light
/// if there is one, and one more small beside it. [signs] come oldest first.
List<SignMark> visibleSigns(List<RoadSign> signs, MapCamera camera) {
  final kept = <SignMark>[];
  final spots = <Offset>[];
  final view = (Offset.zero & camera.nonRotatedSize).inflate(signMarkSize);
  for (final s in signs.reversed) {
    final p = camera.latLngToScreenOffset(s.at);
    if (!view.contains(p)) continue;
    final i = spots.indexWhere((q) => (q - p).distance < signMarkGap);
    if (i >= 0) {
      final mark = kept[i];
      if (s.kind == SignKind.trafficLight && mark.sign.kind != s.kind) {
        kept[i] = (sign: s, second: mark.sign.kind);
      } else if (mark.second == null && s.kind != mark.sign.kind) {
        kept[i] = (sign: mark.sign, second: s.kind);
      }
    } else if (kept.length < maxSignMarks) {
      kept.add((sign: s, second: null));
      spots.add(p);
    }
  }
  return kept;
}

/// The signs of the game as a layer of the map. Not tappable.
class SignMarksLayer extends StatelessWidget {
  final List<RoadSign> signs;

  const SignMarksLayer({super.key, required this.signs});

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    return MarkerLayer(markers: [
      for (final m in visibleSigns(signs, camera))
        Marker(
          point: m.sign.at,
          width: signMarkSize + 12,
          height: signMarkSize + 12,
          rotate: true, // upright on a turned map
          child: _Mark(mark: m),
        ),
    ]);
  }
}

class _Mark extends StatelessWidget {
  final SignMark mark;

  const _Mark({required this.mark});

  @override
  Widget build(BuildContext context) {
    final second = mark.second;
    return Semantics(
      label: [mark.sign.kind.semantics, ?second?.semantics].join(' und '),
      excludeSemantics: true,
      child: IgnorePointer(
        child: Stack(alignment: Alignment.center, children: [
          SignIcon(kind: mark.sign.kind, size: signMarkSize),
          if (second != null)
            Positioned(right: 0, bottom: 0, child: SignIcon(kind: second, size: _badgeSize)),
        ]),
      ),
    );
  }
}
