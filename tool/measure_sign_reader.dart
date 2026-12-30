// Measures the sign reader on real photos: the German Traffic Sign Detection
// Benchmark (FullIJCNN2013, not part of this repository).
//
//     dart run tool/measure_sign_reader.dart <folder> [from] [to] [-v]
//
// The photos 600 to 899 are only for the last check, never for tuning.
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:navi/services/sign_reader/sign_reader.dart';

import 'sign_photos.dart';

typedef _Result = ({int photo, List<String> lines, List<(int size, bool ring, int? read)> signs, int wrong, int ms});

void main(List<String> args) async {
  final numbers = args.skip(1).map(int.tryParse).whereType<int>().toList();
  final folder = args.first, from = numbers.isEmpty ? 0 : numbers[0], to = numbers.length < 2 ? 599 : numbers[1];
  final truth = photoSigns(folder);
  const workers = 8;
  final all = (await Future.wait([
    for (var k = 0; k < workers; k++)
      Isolate.run(() => [for (var i = from + k; i <= to; i += workers) _look(folder, i, truth[i] ?? const [])]),
  ])).expand((r) => r).toList()..sort((a, b) => a.photo.compareTo(b.photo));
  if (args.contains('-v')) all.expand((r) => r.lines).forEach(stdout.writeln);
  stdout.writeln('px        signs  ring  read  misread');
  for (final (low, high) in [(0, 20), (20, 24), (24, 28), (28, 32), (32, 40), (40, 56), (56, 999), (0, 999)]) {
    final s = all.expand((r) => r.signs).where((s) => s.$1 >= low && s.$1 < high).toList();
    final ring = s.where((s) => s.$2).length, right = s.where((s) => s.$3 == 1).length;
    final cells = [s.length, ring, right, s.where((s) => s.$3 == 0).length].map((n) => '$n'.padLeft(6)).join();
    stdout.writeln('${'$low-$high'.padRight(8)}$cells');
  }
  final wrong = all.fold(0, (n, r) => n + r.wrong), ms = all.map((r) => r.ms).toList()..sort();
  stdout.writeln(
    'photos ${all.length}, read where no limit is: $wrong, ms median ${ms[ms.length ~/ 2]} most ${ms.last}',
  );
}

_Result _look(String folder, int photo, List<PhotoSign> truth) {
  final name = '${'$photo'.padLeft(5, '0')}.ppm';
  final frame = loadPhoto(File('$folder/$name').readAsBytesSync());
  final watch = Stopwatch()..start();
  final looks = lookAtRings(frame);
  final ms = watch.elapsedMilliseconds;
  final read = looks.where((l) => l.sure >= .9).toList();
  final lines = <String>[], signs = <(int, bool, int?)>[], used = <RingLook>{};
  bool near(double x, double y, PhotoSign s) => max((x - s.x).abs(), (y - s.y).abs()) < s.size * .4;
  for (final s in truth) {
    final limit = photoLimits[s.cls];
    if (limit == null) continue;
    final ring = looks.where((l) => near(l.ring.x, l.ring.y, s)).firstOrNull;
    final mine = read.where((r) => near(r.ring.x, r.ring.y, s)).toList();
    used.addAll(mine);
    final how = mine.isEmpty ? null : (mine.every((r) => r.kmh == limit) ? 1 : 0);
    signs.add((s.size, ring != null, how));
    if (how != 1) {
      lines.add(
        '$name $limit ${s.size} px at ${s.x},${s.y}: ${ring == null ? 'no ring' : 'maybe ${ring.kmh} ${ring.sure.toStringAsFixed(2)}'}',
      );
    }
  }
  var wrong = 0;
  for (final r in read.where((r) => !used.contains(r))) {
    wrong++;
    lines.add(
      '$name NO LIMIT read ${r.kmh} ${r.ring.diameter} px at ${r.ring.x},${r.ring.y} ${r.sure.toStringAsFixed(2)}',
    );
  }
  return (photo: photo, lines: lines, signs: signs, wrong: wrong, ms: ms);
}
