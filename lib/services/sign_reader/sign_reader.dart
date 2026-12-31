import 'dart:typed_data';

import 'seen_sign.dart';
import 'sign_plate.dart';

/// A place in a picture, in pixels of the y plane as the sensor gave it.
class SignSpot {
  final double x, y;

  /// Half the width of the outer edge.
  final double radius;
  const SignSpot(this.x, this.y, this.radius);

  int get diameter => (radius * 2).round();
}

/// What a sign says: a limit or one of the others.
typedef Seen = ({int? kmh, SeenSign? sign});

/// A place in a picture, what it most likely is, how sure that is, and how likely it is
/// a sign Navi knows at all (0 to 1). [wide]: its width for its height, less than 1 for a
/// sign that is turned away. [plate]: what stands below it, null if nobody looked, and how
/// sure that is.
typedef SignLook = ({
  SignSpot ring,
  Seen what,
  double sure,
  double chance,
  double wide,
  SignPlate? plate,
  double plateSure,
});

/// Numbers per look, see android/app/src/main/cpp/sign_reader.h, where signs are read.
const _perLook = 9;

/// The looks as the reader gives them.
List<SignLook> looksFrom(Float32List numbers) => [
  for (var i = 0; i + _perLook <= numbers.length; i += _perLook)
    if (_what(numbers[i + 3].round()) case final what?)
      (
        ring: SignSpot(numbers[i], numbers[i + 1], numbers[i + 2]),
        what: what,
        sure: numbers[i + 4],
        chance: numbers[i + 5],
        wide: numbers[i + 6],
        plate: plateFrom(numbers[i + 7]),
        plateSure: numbers[i + 8],
      ),
];

Seen? _what(int sign) => switch (sign) {
  >= 1 && <= 13 => (kmh: sign * 10, sign: null),
  >= 100 when sign - 100 < SeenSign.values.length => (kmh: null, sign: SeenSign.values[sign - 100]),
  _ => null,
};
