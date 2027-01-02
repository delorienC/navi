// Measures how the plates below signs are read on real photos: the German Traffic Sign
// Detection Benchmark (FullIJCNN2013, not part of this repository), see tool/plates.json.
//
//     dart run tool/measure_plates.dart <folder> [from] [to]
//
// The photos 600 to 899 are only for the last check, never for tuning.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:navi/services/sign_reader/sign_plate.dart';

import 'native_reader.dart';
import 'sign_photos.dart';

/// What a plate with the letters of tool/draw_plates.py says.
SignPlate _meaning(String text) {
  final hours = RegExp(r'^(\d+)-(\d+)h$').firstMatch(text);
  if (hours != null) return (kind: PlateKind.hours, value: int.parse(hours[1]!) * 100 + int.parse(hours[2]!));
  final far = RegExp(r'^\^?([\d,]+)(k?)m\^?$').firstMatch(text);
  if (far != null) {
    final metres = double.parse(far[1]!.replaceAll(',', '.')) * (far[2] == 'k' ? 1000 : 1);
    return (kind: text.startsWith('^') ? PlateKind.length : PlateKind.distance, value: metres.round());
  }
  final kind = switch (text) {
    '' => PlateKind.none,
    'N' => PlateKind.wet,
    'T' => PlateKind.lorries,
    _ => PlateKind.other,
  };
  return (kind: kind, value: 0);
}

void main(List<String> args) {
  final from = args.length > 1 ? int.parse(args[1]) : 0, to = args.length > 2 ? int.parse(args[2]) : 599;
  final known = jsonDecode(File('tool/plates.json').readAsStringSync()) as Map<String, dynamic>;
  final reader = NativeReader(), tally = <String, int>{};
  for (final MapEntry(key: photo, value: signs) in photoSigns(args.first).entries) {
    if (photo < from || photo > to) continue;
    final looks = reader.look(loadPhoto(File('${args.first}/${'$photo'.padLeft(5, '0')}.ppm').readAsBytesSync()));
    for (final (k, s) in signs.indexed) {
      final name = '$photo.$k';
      if (known.containsKey(name) && known[name] == null) continue; // nobody can read it
      final near = looks.where((l) => max((l.ring.x - s.x).abs(), (l.ring.y - s.y).abs()) < s.size * .4);
      final plate = near.where((l) => l.plate != null).firstOrNull;
      if (plate == null) continue;
      final truth = _meaning(known[name] as String? ?? ''), read = plate.plate!;
      final silent = read.kind == PlateKind.none || read.kind == PlateKind.other;
      final says = read == truth ? 'right' : (silent ? 'silent' : 'WRONG');
      final kind = '${truth.kind.name} $says';
      tally[kind] = (tally[kind] ?? 0) + 1;
      if (says != 'right') stdout.writeln('$name $truth read as $read ${plate.plateSure.toStringAsFixed(2)}');
    }
  }
  tally.forEach((k, n) => stdout.writeln('${k.padRight(20)} $n'));
}
