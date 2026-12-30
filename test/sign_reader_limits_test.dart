import 'package:flutter_test/flutter_test.dart';
import 'package:navi/services/sign_reader/camera_frame.dart';
import 'package:navi/services/sign_reader/sign_reader.dart';

import 'support/drawn_signs.dart';

/// Reads every limit and counts: none may be read as another value.
void _readAll(String what, CameraFrame Function(Face face) scene, {double atLeast = 1}) {
  final missed = <int>[];
  for (final kmh in signLimits) {
    final seen = readLimits(scene(limitSign('$kmh')));
    expect(seen.map((s) => s.kmh), anyOf(isEmpty, [kmh]), reason: '$what: a wrong value for $kmh');
    if (seen.isEmpty) missed.add(kmh);
  }
  final share = 1 - missed.length / signLimits.length;
  // ignore: avoid_print
  print('$what: ${signLimits.length - missed.length}/${signLimits.length} read, missed $missed');
  expect(share, greaterThanOrEqualTo(atLeast), reason: what);
}

CameraFrame _one(Face face, double d, {double tilt = 0, double light = 1, double noise = 6, int blur = 0}) => picture(
  [Placed(face, 161.3, 120.7, d, tilt: tilt)],
  light: light,
  noise: noise,
  blur: blur,
);

void main() {
  setUpAll(loadPlates);

  test('reads every limit from 26 pixels on', () {
    for (final d in [26.0, 32.0, 40.0, 56.0, 90.0, 160.0]) {
      _readAll('$d px', (f) => _one(f, d), atLeast: .9);
    }
  });

  test('below 24 pixels it rather says nothing than guesses', () {
    for (final d in [14.0, 16.0, 18.0, 20.0, 22.0]) {
      _readAll('$d px', (f) => _one(f, d), atLeast: 0);
    }
  });

  test('reads turned, blurred, dark and noisy signs', () {
    _readAll('turned 8', (f) => _one(f, 70, tilt: 8), atLeast: .8);
    _readAll('turned -8', (f) => _one(f, 70, tilt: -8), atLeast: .8);
    _readAll('blurred', (f) => _one(f, 70, blur: 2), atLeast: .75);
    _readAll('dusk', (f) => _one(f, 70, light: .4), atLeast: .9);
    // On the first drive nothing was read: real signs are often this dark.
    _readAll('against the light', (f) => _one(f, 70, light: .14, noise: 2), atLeast: .9);
    _readAll('noisy', (f) => _one(f, 70, noise: 40), atLeast: .75);
  });

  test('reads a sign with a small part covered', () {
    _readAll('leaf on the ring', (face) {
      return _one((x, y) => x > .45 && y < -.55 ? (60, 90, 40) : face(x, y), 80);
    }, atLeast: .9);
  });

  test('a covered digit is not read as a smaller limit', () {
    for (final cover in [white, black, (60, 90, 40)]) {
      for (final kmh in [100, 110, 120, 130]) {
        for (final from in [-.3, -.2, -.1]) {
          final face = limitSign('$kmh');
          final frame = _one((x, y) => x < from && x > -.74 && y.abs() < .5 ? cover : face(x, y), 90);
          expect(readLimits(frame).map((s) => s.kmh), anyOf(isEmpty, [kmh]), reason: '$kmh $cover $from');
        }
      }
    }
  });

  test('turns the picture upright and keeps to the strides', () {
    for (final rotation in [0, 90, 180, 270]) {
      final frame = picture(
        [Placed(limitSign('70'), 100.5, 80.5, 64)],
        rotation: rotation,
        padding: 16,
        pixelStride: 2,
        noise: 6,
      );
      final seen = readLimits(frame);
      expect(seen.map((s) => s.kmh), [70], reason: '$rotation');
      expect(seen.first.diameter, closeTo(64, 4));
      expect(seen.first.score, inInclusiveRange(.6, 1));
    }
  });

  test('finds two signs on a background of boxes, the wider one first', () {
    final frame = picture(
      [Placed(limitSign('30'), 90, 110, 48), Placed(limitSign('100'), 230, 110, 72)],
      background: (x, y) => y > 170 ? (90, 90, 90) : ((x ~/ 24 + y ~/ 24).isEven ? (120, 110, 100) : sky),
      noise: 8,
    );
    expect(readLimits(frame).map((s) => s.kmh), [100, 30]);
  });

  test('reads the sign of a zone on its square plate', () {
    final frame = picture([
      Placed((x, y) => x.abs() < 1.4 && y > -1.4 && y < 2 ? white : null, 160, 110, 70),
      Placed(limitSign('30'), 160, 110, 70),
    ]);
    expect(readLimits(frame).map((s) => s.kmh), [30]);
  });

  test('a picture of 1920 x 1080 is read fast enough', () {
    final frame = picture(
      [Placed(limitSign('80'), 1500, 400, 90), Placed(limitSign('100'), 400, 420, 60)],
      width: 1920,
      height: 1080,
      noise: 8,
    );
    readLimits(frame); // warm up
    final watch = Stopwatch()..start();
    for (var i = 0; i < 10; i++) {
      expect(readLimits(frame).map((s) => s.kmh), [80, 100]);
    }
    final each = watch.elapsedMilliseconds / 10;
    // ignore: avoid_print
    print('1920 x 1080: $each ms');
    expect(each, lessThan(500)); // wide, so a busy machine does not fail it
  });
}
