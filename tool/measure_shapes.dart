// Measures how well the signs besides the limits are found and told apart on real
// photos: the German Traffic Sign Detection Benchmark (not part of this repository).
//
//     dart run tool/measure_shapes.dart <folder> [from] [to] [-v]
//
// The photos 600 to 899 are only for the last check, never for tuning.
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:navi/services/sign_reader/seen_sign.dart';
import 'package:navi/services/sign_reader/sign_shape_net.dart';

import 'sign_photos.dart';

/// Surer than this counts as read.
const _bounds = [.8, .9, .95];

typedef _Result = ({List<(int cls, int size, double sure, bool right)> signs, List<String> wrong, List<double> none});

void main(List<String> args) async {
  final numbers = args.skip(1).map(int.tryParse).whereType<int>().toList();
  final folder = args.first, from = numbers.isEmpty ? 0 : numbers[0], to = numbers.length < 2 ? 599 : numbers[1];
  final truth = photoSigns(folder), watch = Stopwatch()..start();
  const workers = 10;
  final all = (await Future.wait([
    for (var k = 0; k < workers; k++)
      Isolate.run(() => [for (var i = from + k; i <= to; i += workers) _look(folder, i, truth[i] ?? const [])]),
  ])).expand((r) => r).toList();
  final signs = all.expand((r) => r.signs).toList(), none = all.expand((r) => r.none).toList();
  if (args.contains('-v')) all.expand((r) => r.wrong).forEach(stdout.writeln);
  for (final s in SeenSign.values) {
    final mine = signs.where((x) => x.$1 == s.photoClass && x.$2 >= 28);
    stdout.writeln('${s.name.padRight(22)} ${mine.where((x) => x.$4 && x.$3 >= .9).length}/${mine.length}');
  }
  for (final b in _bounds) {
    for (final (low, high) in const [(0, 28), (28, 44), (44, 999)]) {
      final s = signs.where((x) => x.$2 >= low && x.$2 < high);
      final right = s.where((x) => x.$4 && x.$3 >= b).length, wrong = s.where((x) => !x.$4 && x.$3 >= b).length;
      stdout.writeln('sure $b, $low-$high px: ${s.length} signs, right $right, another sign $wrong');
    }
    stdout.writeln('sure $b: read where none of them is ${none.where((x) => x >= b).length}, photos ${all.length}');
  }
  stdout.writeln('${watch.elapsed.inSeconds} s');
}

_Result _look(String folder, int photo, List<PhotoSign> truth) {
  final name = '${'$photo'.padLeft(5, '0')}.ppm';
  final looks = lookAtShapes(loadPhoto(File('$folder/$name').readAsBytesSync()));
  final kinds = {for (final s in SeenSign.values) s.photoClass};
  final signs = <(int, int, double, bool)>[], wrong = <String>[], used = <ShapeLook>{};
  for (final s in truth.where((s) => kinds.contains(s.cls))) {
    final l = looks.where((l) => max((l.at.x - s.x).abs(), (l.at.y - s.y).abs()) < s.size * .4).firstOrNull;
    if (l != null) used.add(l);
    final right = l?.sign.photoClass == s.cls;
    signs.add((s.cls, s.size, l?.sure ?? 0, right));
    if (l != null && !right && l.sure > .8) {
      wrong.add('$name class ${s.cls} ${s.size} px read ${l.sign.name} ${l.sure}');
    }
  }
  final none = looks.where((l) => !used.contains(l)).toList();
  wrong.addAll([
    for (final l in none)
      if (l.sure > .8) '$name NONE read ${l.sign.name} ${l.sure} ${l.at.diameter} px at ${l.at.x},${l.at.y}',
  ]);
  return (signs: signs, wrong: wrong, none: [for (final l in none) l.sure]);
}
