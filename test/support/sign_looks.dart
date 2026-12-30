import 'package:navi/services/sign_reader/red_rings.dart';
import 'package:navi/services/sign_reader/sign_reader.dart';

/// A ring in a picture that the reader takes for the limit [kmh].
RingLook sign(int kmh, {double sure = .97, double x = 160, double y = 90, double px = 50}) =>
    (ring: RedRing(x, y, px / 2, .8), kmh: kmh, sure: sure, chance: .99);

/// A ring with something else in it.
RingLook other({double x = 40, double y = 40}) => (ring: RedRing(x, y, 20, .7), kmh: 50, sure: .01, chance: .02);
