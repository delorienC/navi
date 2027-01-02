// Writes the pictures the net for the other signs learns from, see tool/train_shape_net.py.
//
//     dart run tool/dump_shape_patches.dart <GTSDB folder> <GTSRB Images folder> <out folder>
//
// One record: kind (0 none, else the place in SeenSign + 1), width in pixels, track
// (2 bytes), then the patch with three planes.
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:navi/services/sign_reader/camera_frame.dart';
import 'package:navi/services/sign_reader/seen_sign.dart';
import 'package:navi/services/sign_reader/sign_reader.dart';

import 'native_reader.dart';
import 'sign_photos.dart';

final _kinds = {for (final s in SeenSign.values) s.photoClass: s.index + 1};

void _write(NativeReader reader, BytesBuilder to, CameraFrame f, SignSpot at, int kind, int track) => to
  ..add([kind, min(255, at.diameter), track & 255, track >> 8])
  ..add(reader.patch(f, at, shape: true));

/// The finder is not quite right either.
SignSpot _shaken(double x, double y, double size, Random random) {
  double shake(double by) => (random.nextDouble() * 2 - 1) * by * size;
  return SignSpot(x + shake(.08), y + shake(.08), size / 2 * (1 + (random.nextDouble() - .5) * .3));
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
          for (final at in reader.places(f, shapes: true)) {
            bool near(PhotoSign s, double by, double grown) =>
                max((at.x - s.x).abs(), (at.y - s.y).abs()) < s.size * by && (at.radius * 2 / s.size - 1).abs() < grown;
            final sign = signs.where((s) => near(s, .16, .25)).firstOrNull;
            // Neither clearly the sign nor clearly beside it: nothing to learn from.
            if (sign == null && signs.any((s) => near(s, .4, .5))) continue;
            _write(reader, to, f, at, sign == null ? 0 : _kinds[sign.cls] ?? 0, 60000 + i);
          }
          for (final s in signs.where((s) => s.size >= 20)) {
            for (var n = 0; n < 6; n++) {
              _write(reader, to, f, _shaken(s.x, s.y, s.size.toDouble(), random), _kinds[s.cls] ?? 0, 60000 + i);
            }
          }
        }
        return to.takeBytes();
      }),
  ]);
  File('$out/shape_photos.bin').writeAsBytesSync([for (final part in a) ...part]);
  final folders = Directory(crops).listSync().whereType<Directory>().map((d) => d.path).toList()..sort();
  final b = await Future.wait([
    for (var k = 0; k < workers; k++)
      Isolate.run(() {
        final reader = NativeReader(), to = BytesBuilder(), random = Random(k);
        for (var n = k; n < folders.length; n += workers) {
          final cls = int.parse(folders[n].split('/').last), kind = _kinds[cls] ?? 0;
          final list = File('${folders[n]}/GT-${'$cls'.padLeft(5, '0')}.csv').readAsLinesSync().skip(1);
          for (final line in list) {
            final p = line.split(';');
            final [l, t, r, b] = p.sublist(3, 7).map(int.parse).toList();
            if (r - l < 18) continue;
            final f = loadPhoto(File('${folders[n]}/${p[0]}').readAsBytesSync());
            final track = cls * 100 + int.parse(p[0].split('_').first) % 100;
            for (var again = 0; again < (kind > 0 ? 2 : 1); again++) {
              _write(reader, to, f, _shaken((l + r) / 2, (t + b) / 2, (r - l).toDouble(), random), kind, track);
            }
          }
        }
        return to.takeBytes();
      }),
  ]);
  final file = File('$out/shape_crops.bin').openSync(mode: FileMode.write);
  b.forEach(file.writeFromSync);
  file.closeSync();
}
