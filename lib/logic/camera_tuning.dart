import '../services/sign_reader/sign_view.dart';
import 'camera_sight.dart';

/// How the camera shall take its pictures; what is null it decides by itself.
typedef CameraSettings = ({int? nanos, int? iso, double? focus});

/// Keeps the pictures good for reading signs from a moving car: exposed for a short time,
/// so that nothing is smeared, and sharp in the distance, not on drops on the windscreen.
class CameraTuning {
  /// A sign beside the road moves some 380 pixels a second at 60 km/h, 20 m before the
  /// car. Smeared over 6 pixels half of the signs are not read any more, over 12 none.
  static const longest = 8000000, inTheDark = 16000000;

  /// More makes the picture so grainy that nothing is won.
  static const mostIso = 6400, leastIso = 100;

  /// 10 m: from 5 m on everything is sharp.
  static const far = .1;

  /// Less light than this and nothing is seen but lamps.
  static const dark = 10.0;

  /// Measured with photos that were blurred: at .28 most signs are read, at .24 few.
  static const blurred = .26;

  /// A picture that takes longer (ms): of signs close behind each other some are missed.
  static const slow = 350;

  static const _every = Duration(milliseconds: 800);

  CameraSettings _now = (nanos: null, iso: null, focus: far);
  DateTime? _changedAt;

  CameraSettings get settings => _now;

  /// A new drive. [focus]: the distance the driver chose, null for none.
  void start(double? focus) {
    _now = (nanos: null, iso: null, focus: focus ?? far);
    _changedAt = null;
  }

  /// Why the picture is poor, null if it is good.
  PoorSight? judge(SignView v) {
    if (v.light < dark) return PoorSight.dark;
    final sharp = v.sharp;
    if (sharp != null && sharp < blurred) return PoorSight.blurred;
    return v.ms > slow ? PoorSight.slow : null;
  }

  /// What to change after the picture [v], null for nothing. [staysBlurred]: the
  /// pictures have been blurred for a while.
  CameraSettings? next(SignView v, DateTime now, {required bool chosen, required bool staysBlurred}) {
    final last = _changedAt;
    // The camera needs some pictures until a change is seen.
    if (last != null && now.difference(last) < _every) return null;
    final (:nanos, :iso) = _light(v);
    // The lens does not know its distances well on every phone: then the camera decides.
    final focus = staysBlurred && !chosen ? null : _now.focus;
    final next = (nanos: nanos, iso: iso, focus: focus);
    if (next == _now) return null;
    _changedAt = now;
    return _now = next;
  }

  ({int? nanos, int? iso}) _light(SignView v) {
    final time = _now.nanos, sense = _now.iso;
    if (time == null || sense == null) {
      final its = v.nanos, own = v.iso;
      if (its == null || own == null || its <= longest * 1.25) return (nanos: null, iso: null);
      return (nanos: longest, iso: (own * its / longest).round().clamp(leastIso, mostIso));
    }
    if (v.light > 130) {
      if (time > longest) return (nanos: longest, iso: sense);
      final less = (sense * 100 / v.light).round();
      // Bright again: the camera exposes shortly by itself.
      return less <= leastIso ? (nanos: null, iso: null) : (nanos: time, iso: less);
    }
    if (v.light < 50) {
      if (sense < mostIso) {
        final more = (60 / v.light.clamp(1, 60)).clamp(1.0, 1.6);
        return (nanos: time, iso: (sense * more).round().clamp(leastIso, mostIso));
      }
      if (v.light < 30) return (nanos: inTheDark, iso: sense);
    }
    return (nanos: time, iso: sense);
  }
}
