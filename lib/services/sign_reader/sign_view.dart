import 'dart:typed_data';

import 'sign_arch.dart';
import 'sign_reader.dart';

/// Where a sign is in the upright picture: its middle in shares of the width and the height,
/// its radius in shares of the width.
typedef SignBox = ({double x, double y, double r});

/// What the camera saw in one picture: the signs, and how good the picture was.
class SignView {
  final List<SignLook> looks;

  /// Small pictures of what may be read, see SignPictures.
  final Map<SignLook, Uint8List> cuts;

  /// The size in pixels of the part the camera gives, and the degrees to turn it
  /// clockwise until it is upright.
  final int width, height, rotation;

  /// How far right of the middle the road ends, see SignArch.
  final double right;

  /// How bright (0 to 255) and how sharp (0 to 1) it is where signs are looked for;
  /// [sharp] is null where nothing in the picture tells it.
  final double light;
  final double? sharp;

  /// How much the colour differs from place to place: grain in the dark.
  final double? grain;

  /// The number of the whole photo that was taken of this picture, null for none.
  final int? photo;

  /// How long reading took, and how long the phone really worked on it. Null: unknown.
  final int ms;
  final int? cpu;

  /// How hot the phone is (0 to 6), and whether it saves power.
  final int? heat;
  final bool? saver;

  /// How the picture was taken: the time it was exposed, the sensitivity, and the
  /// distance of the lens in dioptres. Null: the camera does not tell.
  final int? nanos, iso;
  final double? lens;

  const SignView(
    this.looks, {
    required this.width,
    required this.height,
    this.rotation = 0,
    this.right = 0,
    this.light = 110,
    this.sharp,
    this.grain,
    this.cuts = const {},
    this.photo,
    this.ms = 0,
    this.cpu,
    this.heat,
    this.saver,
    this.nanos,
    this.iso,
    this.lens,
  });

  /// The whole photo this sign is in, and where; null if none was taken.
  ({int id, SignBox box})? photoOf(SignLook look) {
    final id = photo, ring = look.ring;
    if (id == null) return null;
    final (x, y) = switch (rotation) {
      90 => (1 - ring.y / height, ring.x / width),
      180 => (1 - ring.x / width, 1 - ring.y / height),
      270 => (ring.y / height, 1 - ring.x / width),
      _ => (ring.x / width, ring.y / height),
    };
    return (id: id, box: (x: x, y: y, r: ring.radius / (rotation % 180 == 0 ? width : height)));
  }

  /// How far (m) the sign stands to the right of where the road ends; less than 0: to the
  /// left. A sign is taken to be 60 cm wide.
  double aside(SignLook look) {
    final off = switch (rotation) {
      90 => height / 2 - look.ring.y,
      180 => width / 2 - look.ring.x,
      270 => look.ring.y - height / 2,
      _ => look.ring.x - width / 2,
    };
    final lies = rotation % 180 != 0, across = lies ? height : width, up = (lies ? width : height) / SignArch.given;
    return (off - right * (across > up ? across : up)) * .6 / (look.ring.radius * 2);
  }
}
