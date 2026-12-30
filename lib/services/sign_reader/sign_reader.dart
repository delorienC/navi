import 'camera_frame.dart';
import 'digit_match.dart';
import 'disc_ink.dart';
import 'red_rings.dart';

/// A speed limit sign in a picture: its value, how sure the reader is (0 to 1)
/// and the width of the red ring in pixels.
typedef SeenLimit = ({int kmh, double score, int diameter});

/// The values a German sign can show.
const signLimits = {5, 10, 20, 30, 40, 50, 60, 70, 80, 90, 100, 110, 120, 130};

/// The speed limit signs in [frame], the widest first. What is not clearly a
/// limit is left out: a wrong limit is worse than none. A pure function, so it
/// can run in an isolate.
List<SeenLimit> readLimits(CameraFrame frame) {
  final seen = <SeenLimit>[];
  for (final ring in findRedRings(frame)) {
    final digits = discDigits(frame, ring);
    if (digits == null) continue;
    final read = readNumber(digits);
    if (read == null || !signLimits.contains(read.value)) continue;
    seen.add((kmh: read.value, score: read.score, diameter: ring.diameter));
  }
  return seen..sort((a, b) => b.diameter.compareTo(a.diameter));
}
