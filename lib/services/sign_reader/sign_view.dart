import 'sign_reader.dart';

/// What the camera saw in one picture: the signs, and how good the picture was.
class SignView {
  final List<SignLook> looks;

  /// The size in pixels of the part the camera gives, and the degrees to turn it
  /// clockwise until it is upright.
  final int width, height, rotation;

  /// How bright (0 to 255) and how sharp (0 to 1) it is where signs are looked for;
  /// [sharp] is null where nothing in the picture tells it.
  final double light;
  final double? sharp;

  /// How long reading took.
  final int ms;

  /// How the picture was taken: the time it was exposed, the sensitivity, and the
  /// distance of the lens in dioptres. Null: the camera does not tell.
  final int? nanos, iso;
  final double? lens;

  const SignView(
    this.looks, {
    required this.width,
    required this.height,
    this.rotation = 0,
    this.light = 110,
    this.sharp,
    this.ms = 0,
    this.nanos,
    this.iso,
    this.lens,
  });

  /// How far (m) the sign stands to the right of where the camera looks; less than 0: to
  /// the left. A sign is taken to be 60 cm wide.
  double aside(SignLook look) {
    final off = switch (rotation) {
      90 => height / 2 - look.ring.y,
      180 => width / 2 - look.ring.x,
      270 => look.ring.y - height / 2,
      _ => look.ring.x - width / 2,
    };
    return off * .6 / (look.ring.radius * 2);
  }
}
