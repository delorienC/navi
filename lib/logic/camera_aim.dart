import 'dart:ui';

import 'package:shared_preferences/shared_preferences.dart';

import '../services/sign_reader/sign_arch.dart';

/// What the driver has chosen for the camera, kept on the phone: how far away it is sharp,
/// and for each way the phone is held where the road ends in the picture. So the phone may
/// be turned to the driver, and the camera still looks for signs beside the road.
class CameraAim {
  static const _focusKey = 'camera_focus', _endsKey = 'camera_ends';

  /// The distance the lens is kept at, in dioptres; null: in the distance.
  double? focus;
  final _ends = <int, Offset>{};
  Future<void>? _loaded;

  Future<void> load() => _loaded ??= () async {
    final prefs = await SharedPreferences.getInstance();
    focus = prefs.getDouble(_focusKey);
    for (final raw in prefs.getStringList(_endsKey) ?? const <String>[]) {
      final parts = raw.split(' ').map(double.tryParse).nonNulls.toList();
      if (parts.length == 3 && parts.every((v) => v.isFinite)) _ends[parts[0].toInt()] = Offset(parts[1], parts[2]);
    }
  }();

  /// See SignArch; [rotation]: how the picture of the camera lies, in degrees.
  Offset endAt(int rotation) => _ends[rotation] ?? Offset.zero;

  /// Whether the driver chose something for the phone held like this.
  bool chosen(int rotation) => focus != null || _ends.containsKey(rotation);

  Future<void> setFocus(double? distance) async {
    await load();
    focus = distance;
    final prefs = await SharedPreferences.getInstance();
    distance == null ? await prefs.remove(_focusKey) : await prefs.setDouble(_focusKey, distance);
  }

  /// The road ends at [share] of the upright picture, which is [width] x [height] large;
  /// null: in the middle. Gives the edge it is too close to. Not kept before [keepEnds].
  RoadOff? setEnd(int rotation, Offset? share, double width, double height) {
    final found = share == null ? null : SignArch.endAt(share, width, height);
    found == null ? _ends.remove(rotation) : _ends[rotation] = found.end;
    return found?.off;
  }

  Future<void> keepEnds() async => (await SharedPreferences.getInstance()).setStringList(_endsKey, [
    for (final MapEntry(:key, :value) in _ends.entries)
      '$key ${value.dx.toStringAsFixed(4)} ${value.dy.toStringAsFixed(4)}',
  ]);
}
