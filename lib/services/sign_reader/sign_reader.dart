import 'camera_frame.dart';
import 'red_rings.dart';
import 'sign_net.dart';
import 'sign_patch.dart';

/// A speed limit sign in a picture: its value, how sure the reader is (0 to 1)
/// and the width of the red ring in pixels.
typedef SeenLimit = ({int kmh, double score, int diameter});

/// The values the reader knows.
const signLimits = {10, 20, 30, 40, 50, 60, 70, 80, 90, 100, 110, 120, 130};

/// Surer than this: a limit.
const _enough = .9;

/// What one red ring may be: the likeliest limit, how sure that is, and how likely
/// it is a limit at all (0 to 1).
typedef RingLook = ({RedRing ring, int kmh, double sure, double chance});

/// Looks at every red ring in [frame]. A pure function, so it can run in an isolate.
List<RingLook> lookAtRings(CameraFrame frame) => [
  for (final ring in findRedRings(frame))
    if (readPatch(signPatch(frame, ring)) case (:final kmh, :final sure, :final chance))
      (ring: ring, kmh: kmh, sure: sure, chance: chance),
];

/// The speed limit signs in [frame], the widest first. What is not clearly a limit
/// is left out: a wrong limit is worse than none.
List<SeenLimit> readLimits(CameraFrame frame) => limitsOf(lookAtRings(frame));

List<SeenLimit> limitsOf(List<RingLook> looks) => [
  for (final l in looks)
    if (l.sure >= _enough) (kmh: l.kmh, score: l.sure, diameter: l.ring.diameter),
]..sort((a, b) => b.diameter.compareTo(a.diameter));
