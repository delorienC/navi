import 'package:navi/services/sign_reader/seen_sign.dart';
import 'package:navi/services/sign_reader/sign_reader.dart';

/// A ring in a picture that the reader takes for the limit [kmh].
SignLook sign(int kmh, {double sure = .97, double x = 160, double y = 90, double px = 50, double wide = 1}) =>
    (ring: SignSpot(x, y, px / 2), what: (kmh: kmh, sign: null), sure: sure, chance: .99, wide: wide);

/// Another sign than a limit.
SignLook shape(SeenSign sign, {double sure = .97, double x = 160, double y = 90, double px = 50, double wide = 1}) =>
    (ring: SignSpot(x, y, px / 2), what: (kmh: null, sign: sign), sure: sure, chance: .99, wide: wide);

/// A ring with something else in it.
SignLook other({double x = 40, double y = 40}) =>
    (ring: SignSpot(x, y, 20), what: (kmh: 50, sign: null), sure: .01, chance: .02, wide: 1);
