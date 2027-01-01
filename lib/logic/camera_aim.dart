import 'dart:ui';

import 'package:shared_preferences/shared_preferences.dart';

import '../services/sign_reader/sign_arch.dart';
import 'axes_math.dart';
import 'camera_level.dart';
import 'drive_hints.dart' show Axes;

/// What the driver has chosen for the camera, kept on the phone: how far away it is sharp,
/// and where the road ends in the picture, as long as the phone sits like it did then.
class CameraAim {
  static const _focusKey = 'camera_focus', _endsKey = 'camera_ends_held', _oldKey = 'camera_ends';

  /// The distance the lens is kept at, in dioptres; null: in the distance.
  double? focus;
  final _ends = <int, ({Offset end, Axes? up})>{};
  Future<void>? _loaded;

  Future<void> load() => _loaded ??= () async {
    final prefs = await SharedPreferences.getInstance();
    focus = prefs.getDouble(_focusKey);
    for (final raw in prefs.getStringList(_endsKey) ?? const <String>[]) {
      final parts = raw.split(' ').map(double.tryParse).nonNulls.toList();
      if (!const {3, 6}.contains(parts.length) || !parts.every((v) => v.isFinite)) continue;
      final up = parts.length == 6 ? (x: parts[3], y: parts[4], z: parts[5]) : null;
      _ends[parts[0].toInt()] = (end: Offset(parts[1], parts[2]), up: up);
    }
    // Chosen before the phone did it by itself, for no matter how it sat.
    if (prefs.containsKey(_oldKey)) await prefs.remove(_oldKey);
  }();

  /// What the driver chose, see SignArch; [rotation]: how the picture of the camera lies,
  /// in degrees; [up]: how the phone sits. Null: nothing, or the phone sat another way.
  Offset? endAt(int rotation, Axes? up) {
    final mine = _ends[rotation], then = mine?.up;
    return then != null && up != null && then.apart(up) > CameraLevel.sameWay ? null : mine?.end;
  }

  Future<void> setFocus(double? distance) async {
    await load();
    focus = distance;
    final prefs = await SharedPreferences.getInstance();
    distance == null ? await prefs.remove(_focusKey) : await prefs.setDouble(_focusKey, distance);
  }

  /// The road ends at [share] of the upright picture, which is [width] x [height] large;
  /// null: the phone finds it. Gives the edge it is too close to. Not kept before [keepEnds].
  RoadOff? setEnd(int rotation, Offset? share, double width, double height, Axes? up) {
    final found = share == null ? null : SignArch.endAt(share, width, height);
    found == null ? _ends.remove(rotation) : _ends[rotation] = (end: found.end, up: up);
    return found?.off;
  }

  Future<void> keepEnds() async => (await SharedPreferences.getInstance()).setStringList(_endsKey, [
    for (final MapEntry(:key, :value) in _ends.entries)
      [
        '$key',
        for (final v in [value.end.dx, value.end.dy, ?value.up?.x, ?value.up?.y, ?value.up?.z]) v.toStringAsFixed(4),
      ].join(' '),
  ]);
}
