import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

const _res = 'android/app/src/main/res';
const _ios = 'ios/Runner/Assets.xcassets/AppIcon.appiconset';

/// Red, green, blue and alpha of [file] at a place given as parts of its size.
Future<(int size, List<int> Function(double x, double y))> _pixels(File file) async {
  final codec = await ui.instantiateImageCodec(file.readAsBytesSync());
  final image = (await codec.getNextFrame()).image;
  final data = (await image.toByteData())!;
  final n = image.width;
  expect(image.height, n, reason: file.path);
  return (
    n,
    (double x, double y) {
      final i = ((y * (n - 1)).round() * n + (x * (n - 1)).round()) * 4;
      return [for (var k = 0; k < 4; k++) data.getUint8(i + k)];
    },
  );
}

void _isTheSign(List<int> Function(double, double) at, String reason) {
  final ring = at(.5 - 300 / 1024, .5), arrow = at(.5, .5);
  expect(ring[0], greaterThan(170), reason: '$reason: red ring');
  expect(ring[1] + ring[2], lessThan(110), reason: '$reason: red ring');
  expect(arrow.take(3), everyElement(lessThan(60)), reason: '$reason: black arrow');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('iPhone: every size shows the sign with the arrow and has no see-through part', () async {
    final entries = (jsonDecode(File('$_ios/Contents.json').readAsStringSync()) as Map)['images'] as List;
    for (final e in entries.cast<Map<String, dynamic>>()) {
      final name = e['filename'] as String;
      final (n, at) = await _pixels(File('$_ios/$name'));
      final points = double.parse((e['size'] as String).split('x').first);
      expect(n, (points * int.parse((e['scale'] as String)[0])).round(), reason: name);
      expect(at(0, 0)[3], 255, reason: name);
      _isTheSign(at, name);
    }
  });

  test('Android: the same sign in every density', () async {
    const sizes = {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192};
    for (final MapEntry(key: density, value: size) in sizes.entries) {
      final (n, at) = await _pixels(File('$_res/mipmap-$density/ic_launcher.png'));
      expect(n, size);
      _isTheSign(at, density);
    }
  });

  test('Android: the icon the launcher cuts to its own shape has all its layers', () {
    final icon = File('$_res/mipmap-anydpi-v26/ic_launcher.xml').readAsStringSync();
    for (final layer in ['background', 'foreground', 'monochrome']) {
      expect(icon, contains('<$layer android:drawable="@drawable/ic_launcher_$layer" />'));
      expect(File('$_res/drawable/ic_launcher_$layer.xml').existsSync(), isTrue);
    }
  });
}
