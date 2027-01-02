import 'package:flutter_test/flutter_test.dart';
import 'package:navi/services/sign_reader/camera_frame.dart';
import 'package:navi/services/sign_reader/sign_plate.dart';

import 'support/drawn_signs.dart';
import 'support/read_signs.dart';

/// What each plate of test/fixtures/plates says.
const _says = <String, SignPlate>{
  'length-2000': (kind: PlateKind.length, value: 2000),
  'distance-200': (kind: PlateKind.distance, value: 200),
  'hours-2206': (kind: PlateKind.hours, value: 2206),
  'wet': (kind: PlateKind.wet, value: 0),
  'lorries': (kind: PlateKind.lorries, value: 0),
  'other': (kind: PlateKind.other, value: 0),
  'length-200': (kind: PlateKind.length, value: 200),
  // "Lärmschutz", and the hours on a second plate below it.
  'words-hours': (kind: PlateKind.hours, value: 2206),
};
const _none = (kind: PlateKind.none, value: 0);

/// An 80 of [d] pixels with [plate] below it.
CameraFrame _with(String? plate, double d, {int rotation = 0, int blur = 0, double light = 1}) => picture(
  [
    Placed(limitSign('80'), 160, 80, d),
    // The plate fills the upper part of its picture, which is as wide as the sign.
    if (plate != null) Placed(plates[plate]!, 160, 80 + d * 1.04, d),
  ],
  background: (x, y) => (90, 110, 80),
  noise: 6,
  blur: blur,
  light: light,
  rotation: rotation,
);

SignPlate? _read(CameraFrame frame) {
  final looks = reader.look(frame, all: false);
  expect(looks, hasLength(1));
  expect(looks.single.what.kmh, 80);
  return looks.single.plate;
}

void main() {
  setUpAll(() async {
    await loadPlates();
    await loadPlates('plates');
  });

  for (final MapEntry(key: name, value: plate) in _says.entries) {
    test('reads the plate $name below a sign', () {
      for (final d in [64.0, 90.0]) {
        expect(_read(_with(name, d)), plate, reason: '$d px');
      }
      expect(_read(_with(name, 80, light: .4)), plate, reason: 'dusk');
      expect(_read(_with(name, 90, blur: 1)), plate, reason: 'blurred');
      for (final rotation in [90, 180, 270]) {
        expect(_read(_with(name, 80, rotation: rotation)), plate, reason: 'turned $rotation');
      }
    });
  }

  test('a sign alone has no plate', () {
    for (final d in [48.0, 64.0, 90.0]) {
      expect(_read(_with(null, d)), _none, reason: '$d px');
    }
  });

  test('a small sign is not asked for its plate', () {
    expect(_read(_with('length-2000', 32)), isNull);
  });

  test('looking for the plate takes little time', () {
    int each(String? plate) {
      final frame = _with(plate, 90);
      _read(frame); // warm up
      final watch = Stopwatch()..start();
      for (var i = 0; i < 10; i++) {
        _read(frame);
      }
      return watch.elapsedMicroseconds ~/ 10;
    }

    final none = each(null), plate = each('hours-2206');
    // ignore: avoid_print
    print('without a plate: $none us, with one: $plate us');
    expect(plate, lessThan(300000)); // wide, so a busy machine does not fail it
  });
}
