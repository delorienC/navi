import '../services/sign_reader/sign_view.dart';
import 'camera_sight.dart';

/// What the camera had to do and how good its pictures were, for the test log. Only
/// numbers: no picture and no place.
class CameraTally {
  int _pictures = 0, _all = 0, _ms = 0, _allMs = 0, _rings = 0, _maybe = 0;

  /// Signs seen in more than one picture, and those that went by without being read.
  int signs = 0, lost = 0;

  final _light = _Mean(), _sharp = _Mean(), _millis = _Mean(), _iso = _Mean(), _lens = _Mean();
  final _poor = <PoorSight, int>{};
  String? _size;

  /// One picture; [all]: read for all signs, [how]: why it is poor.
  void add(SignView v, {required bool all, PoorSight? how}) {
    _pictures++;
    _ms += v.ms;
    if (all) {
      _all++;
      _allMs += v.ms;
    }
    _rings += v.looks.length;
    _maybe += v.looks.where((l) => l.chance >= .5).length;
    _light.add(v.light);
    _sharp.add(v.sharp);
    final nanos = v.nanos;
    _millis.add(nanos == null ? null : nanos / 1e6);
    _iso.add(v.iso);
    _lens.add(v.lens);
    if (how != null) _poor[how] = (_poor[how] ?? 0) + 1;
    _size = '${v.width}x${v.height}';
  }

  Map<String, Object?> toJson() => {
    'pictures': _pictures,
    if (_pictures > 0) 'ms': (_ms / _pictures).round(),
    if (_all > 0) 'ms_all': (_allMs / _all).round(),
    'rings': _rings, // places looked at
    'maybe': _maybe, // of them perhaps a sign
    'signs': signs,
    'lost': lost,
    'light': _light.value,
    'sharp': _sharp.value,
    'exposed_ms': _millis.value,
    'iso': _iso.value,
    'lens': _lens.value,
    'size': _size,
    for (final MapEntry(:key, :value) in _poor.entries) key.name: value,
  };
}

class _Mean {
  double _sum = 0;
  int _count = 0;

  void add(num? v) {
    if (v == null) return;
    _sum += v;
    _count++;
  }

  double? get value => _count == 0 ? null : double.parse((_sum / _count).toStringAsFixed(2));
}
