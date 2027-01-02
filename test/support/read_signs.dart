import 'package:navi/services/sign_reader/camera_frame.dart';
import 'package:navi/services/sign_reader/seen_sign.dart';
import 'package:navi/services/sign_reader/sign_reader.dart';

import '../../tool/native_reader.dart';

final reader = NativeReader();

/// The limits the reader knows (km/h).
const signLimits = [10, 20, 30, 40, 50, 60, 70, 80, 90, 100, 110, 120, 130];

/// The limits that are read surely, the widest sign first.
List<({int kmh, int diameter, double score})> readLimits(CameraFrame frame, {List<double>? arch}) {
  final looks = reader.look(frame, all: false, arch: arch).where((l) => l.sure >= .9).toList()
    ..sort((a, b) => b.ring.radius.compareTo(a.ring.radius));
  return [for (final l in looks) (kmh: l.what.kmh!, diameter: l.ring.diameter, score: l.sure)];
}

/// The other signs, sure or not.
List<({SeenSign sign, SignSpot at, double sure})> lookAtShapes(CameraFrame frame) => [
  for (final l in reader.look(frame))
    if (l.what.sign case final sign?) (sign: sign, at: l.ring, sure: l.sure),
];
