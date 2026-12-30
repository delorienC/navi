// Writes the pictures the sign net learns from, see tool/train_sign_net.py.
//
//     dart run tool/dump_sign_patches.dart <GTSDB folder> <GTSRB Images folder> <out folder>
//
// One record: kind (0 no limit, else km/h / 10), width in pixels, track (2 bytes),
// then the patch.
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:navi/services/sign_reader/camera_frame.dart';
import 'package:navi/services/sign_reader/sign_reader.dart';

import 'native_reader.dart';
import 'sign_photos.dart';

/// Radius of the red ring as a share of the marked width of a sign.
const _ringShare = .47;

void _write(NativeReader reader, BytesBuilder to, CameraFrame f, SignSpot ring, int kind, int track) => to
  ..add([kind, min(255, ring.diameter), track & 255, track >> 8])
  ..add(reader.patch(f, ring, shape: false));

SignSpot _shaken(double x, double y, double radius, Random random) {
  double shake(double by) => (random.nextDouble() * 2 - 1) * by * radius;
  return SignSpot(x + shake(.1), y + shake(.1), radius + shake(.1));
}

void main(List<String> args) async {
  final [photos, crops, out] = args;
  buildReader();
  const workers = 10;
  final truth = photoSigns(photos);
  // Photos 600 to 899 are only for measuring.
  final a = await Future.wait([
    for (var k = 0; k < workers; k++)
      Isolate.run(() {
        final reader = NativeReader(), to = BytesBuilder(), random = Random(k);
        for (var i = k; i < 600; i += workers) {
          final f = loadPhoto(File('$photos/${'$i'.padLeft(5, '0')}.ppm').readAsBytesSync());
          final signs = truth[i] ?? const <PhotoSign>[];
          bool near(SignSpot r, PhotoSign s, double by) =>
              max((r.x - s.x).abs(), (r.y - s.y).abs()) < s.size * by && (r.radius / s.size - _ringShare).abs() < by;
          for (final ring in reader.places(f, shapes: false)) {
            final sign = signs.where((s) => photoLimits.containsKey(s.cls) && near(ring, s, .12)).firstOrNull;
            // Neither clearly the sign nor clearly beside it: nothing to learn from.
            if (sign == null && signs.any((s) => photoLimits.containsKey(s.cls) && near(ring, s, .5))) continue;
            _write(reader, to, f, ring, sign == null ? 0 : photoLimits[sign.cls]! ~/ 10, 60000 + i);
          }
          for (final s in signs.where((s) => s.size >= 20)) {
            for (var n = 0; n < 6; n++) {
              _write(
                reader,
                to,
                f,
                _shaken(s.x, s.y, s.size * _ringShare, random),
                (photoLimits[s.cls] ?? 0) ~/ 10,
                60000 + i,
              );
            }
          }
        }
        return to.takeBytes();
      }),
  ]);
  File('$out/photos.bin').writeAsBytesSync([for (final part in a) ...part]);
  final folders = Directory(crops).listSync().whereType<Directory>().map((d) => d.path).toList()..sort();
  final b = await Future.wait([
    for (var k = 0; k < workers; k++)
      Isolate.run(() {
        final reader = NativeReader(), to = BytesBuilder(), random = Random(k);
        for (var n = k; n < folders.length; n += workers) {
          final cls = int.parse(folders[n].split('/').last);
          final kind = (photoLimits[cls] ?? 0) ~/ 10;
          final list = File('${folders[n]}/GT-${'$cls'.padLeft(5, '0')}.csv').readAsLinesSync().skip(1);
          for (final line in list) {
            final p = line.split(';');
            final [l, t, r, b] = p.sublist(3, 7).map(int.parse).toList();
            if (r - l < 18) continue;
            final f = loadPhoto(File('${folders[n]}/${p[0]}').readAsBytesSync());
            final track = cls * 100 + int.parse(p[0].split('_').first) % 100;
            for (var again = 0; again < (kind > 0 ? 2 : 1); again++) {
              _write(reader, to, f, _shaken((l + r) / 2, (t + b) / 2, (r - l) * _ringShare, random), kind, track);
            }
          }
        }
        return to.takeBytes();
      }),
  ]);
  final file = File('$out/crops.bin').openSync(mode: FileMode.write);
  b.forEach(file.writeFromSync);
  file.closeSync();
}
