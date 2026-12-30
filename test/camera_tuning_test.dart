import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/camera_sight.dart';
import 'package:navi/logic/camera_tuning.dart';
import 'package:navi/services/sign_reader/sign_view.dart';

SignView _view({double light = 100, double? sharp = .6, int ms = 60, int? nanos, int? iso}) =>
    SignView(const [], width: 320, height: 180, light: light, sharp: sharp, ms: ms, nanos: nanos, iso: iso);

void main() {
  final start = DateTime(2026);

  /// Feeds what a camera with this much light in front of it would give, a second apart.
  CameraTuning tuned(double brightness, {int seconds = 30, bool chosen = false, double? focus}) {
    final t = CameraTuning()..start(focus);
    for (var s = 0; s < seconds; s++) {
      final set = t.settings;
      // By itself the camera exposes for 1/30 s at most and then takes more iso.
      final needs = 1e11 / brightness;
      final nanos = set.nanos ?? (needs / 100).clamp(1e5, 33e6).round();
      final iso = set.iso ?? (needs / nanos).round();
      final light = (100 * nanos * iso / needs).clamp(0, 255).toDouble();
      final v = _view(light: light, nanos: nanos, iso: iso);
      t.next(v, start.add(Duration(seconds: s)), chosen: chosen, staysBlurred: false);
    }
    return t;
  }

  test('by day the camera decides about the light, sharp is the distance', () {
    expect(tuned(1000).settings, (nanos: null, iso: null, focus: CameraTuning.far));
  });

  test('when it exposes too long, the time is short and the sensitivity makes up for it', () {
    final s = tuned(50).settings;
    expect(s.nanos, CameraTuning.longest);
    expect(s.iso, closeTo(250, 70));
  });

  test('at night a little longer, never more than the limits', () {
    final s = tuned(.5, seconds: 60).settings;
    expect((s.nanos, s.iso), (CameraTuning.inTheDark, CameraTuning.mostIso));
  });

  test('bright again after a tunnel, the camera decides again', () {
    final t = tuned(50);
    var now = start.add(const Duration(minutes: 5));
    for (var i = 0; i < 30 && t.settings.nanos != null; i++) {
      now = now.add(const Duration(seconds: 1));
      t.next(_view(light: 250, nanos: t.settings.nanos, iso: t.settings.iso), now, chosen: false, staysBlurred: false);
    }
    expect((t.settings.nanos, t.settings.iso), (null, null));
  });

  test('a camera that does not tell how it exposes is left alone', () {
    final t = CameraTuning()..start(null);
    expect(t.next(_view(light: 20), start, chosen: false, staysBlurred: false), isNull);
  });

  test('blurred for a while, the camera looks for what is sharp, but not when the driver chose it', () {
    final t = CameraTuning()..start(null);
    expect(t.next(_view(), start, chosen: false, staysBlurred: true), (nanos: null, iso: null, focus: null));
    final own = CameraTuning()..start(.3);
    expect(own.next(_view(), start, chosen: true, staysBlurred: true), isNull);
    expect(own.settings.focus, .3);
  });

  test('it waits for the pictures after a change', () {
    final t = CameraTuning()..start(null);
    final v = _view(light: 100, nanos: 30000000, iso: 400);
    expect(t.next(v, start, chosen: false, staysBlurred: false), isNotNull);
    final dark = _view(light: 20, nanos: 8000000, iso: 1500);
    const soon = Duration(milliseconds: 300), later = Duration(seconds: 1);
    expect(t.next(dark, start.add(soon), chosen: false, staysBlurred: false), isNull);
    expect(t.next(dark, start.add(later), chosen: false, staysBlurred: false)!.iso, greaterThan(1500));
  });

  test('why a picture is poor', () {
    final t = CameraTuning();
    expect(t.judge(_view()), isNull);
    expect(t.judge(_view(light: 5, sharp: .1)), PoorSight.dark);
    expect(t.judge(_view(sharp: .2)), PoorSight.blurred);
    expect(t.judge(_view(sharp: null)), isNull, reason: 'nothing in the picture tells it');
    expect(t.judge(_view(ms: 1200)), PoorSight.slow);
  });
}
