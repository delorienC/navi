// Measures the sign reader on real photos: the German Traffic Sign Detection Benchmark
// (FullIJCNN2013, not part of this repository).
//
//     dart run tool/measure_signs.dart <folder> [from] [to] [-v]
//
// The photos 600 to 899 are only for the last check, never for tuning.
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:navi/services/sign_reader/seen_sign.dart';
import 'package:navi/services/sign_reader/sign_reader.dart';

import 'native_reader.dart';
import 'sign_photos.dart';

/// Surer than this counts as read.
const _enough = .9;

typedef _Sign = ({String name, int size, bool found, bool? right});
typedef _Result = ({List<_Sign> signs, List<String> lines, int none, int us});

String _name(Seen s) => s.sign?.name ?? '${s.kmh}';

/// The sign of a class of the benchmark, null for one Navi does not know.
Seen? _seen(int cls) {
  if (photoLimits[cls] case final kmh?) return (kmh: kmh, sign: null);
  final other = SeenSign.values.where((s) => s.photoClass == cls).firstOrNull;
  return other == null ? null : (kmh: null, sign: other);
}

void main(List<String> args) async {
  final numbers = args.skip(1).map(int.tryParse).whereType<int>().toList();
  final folder = args.first, from = numbers.isEmpty ? 0 : numbers[0], to = numbers.length < 2 ? 599 : numbers[1];
  final truth = photoSigns(folder);
  buildReader();
  const workers = 8;
  final all = (await Future.wait([
    for (var k = 0; k < workers; k++)
      Isolate.run(() {
        final reader = NativeReader();
        return [for (var i = from + k; i <= to; i += workers) _look(reader, folder, i, truth[i] ?? const [])];
      }),
  ])).expand((r) => r).toList();
  if (args.contains('-v')) all.expand((r) => r.lines).forEach(stdout.writeln);
  final signs = all.expand((r) => r.signs).toList();
  stdout.writeln('from 28 px up${' ' * 11}signs found right wrong');
  void row(String name, Iterable<_Sign> s) => stdout.writeln(
    name.padRight(24) +
        [
          s.length,
          s.where((s) => s.found).length,
          s.where((s) => s.right == true).length,
          s.where((s) => s.right == false).length,
        ].map((n) => '$n'.padLeft(5)).join(' '),
  );
  bool limit(_Sign s) => int.tryParse(s.name) != null;
  for (final name in {for (final s in signs) s.name}.toList()..sort()) {
    row(name, signs.where((s) => s.name == name && s.size >= 28));
  }
  for (final (low, high) in const [(0, 20), (20, 28), (28, 44), (44, 999), (0, 999)]) {
    row('limits $low-$high px', signs.where((s) => limit(s) && s.size >= low && s.size < high));
    row('others $low-$high px', signs.where((s) => !limit(s) && s.size >= low && s.size < high));
  }
  final us = all.map((r) => r.us).toList()..sort();
  stdout.writeln(
    'photos ${all.length}, read where none of them is: ${all.fold(0, (n, r) => n + r.none)}, '
    'ms median ${us[us.length ~/ 2] / 1000} most ${us.last / 1000}',
  );
}

_Result _look(NativeReader reader, String folder, int photo, List<PhotoSign> truth) {
  final name = '${'$photo'.padLeft(5, '0')}.ppm';
  final frame = loadPhoto(File('$folder/$name').readAsBytesSync());
  final watch = Stopwatch()..start();
  final looks = reader.look(frame);
  final us = watch.elapsedMicroseconds;
  final signs = <_Sign>[], lines = <String>[], used = <SignLook>{};
  for (final s in truth) {
    final what = _seen(s.cls);
    final near = looks.where((l) => max((l.ring.x - s.x).abs(), (l.ring.y - s.y).abs()) < s.size * .4).toList();
    used.addAll(near);
    if (what == null) continue;
    final read = near.where((l) => l.sure >= _enough).toList();
    final right = read.isEmpty ? null : read.every((l) => l.what == what);
    signs.add((name: _name(what), size: s.size, found: near.isNotEmpty, right: right));
    if (right != true) {
      final best = near.map((l) => '${_name(l.what)} ${l.sure.toStringAsFixed(2)}').join(', ');
      lines.add('$name ${_name(what)} ${s.size} px at ${s.x},${s.y}: ${near.isEmpty ? 'not found' : best}');
    }
  }
  final none = looks.where((l) => l.sure >= _enough && !used.contains(l)).toList();
  for (final l in none) {
    lines.add('$name NOTHING read ${_name(l.what)} ${l.ring.diameter} px at ${l.ring.x},${l.ring.y}');
  }
  return (signs: signs, lines: lines, none: none.length, us: us);
}
