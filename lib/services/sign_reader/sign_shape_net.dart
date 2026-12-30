import 'camera_frame.dart';
import 'red_rings.dart';
import 'seen_sign.dart';
import 'sign_net.dart';
import 'sign_patch.dart';
import 'sign_shape_weights.dart';
import 'sign_shapes.dart';

/// What one place in a picture may be: the likeliest sign, how sure that is, and how
/// likely it is any of the signs at all (0 to 1).
typedef ShapeLook = ({RedRing at, SeenSign sign, double sure, double chance});

final _net = SignNet(signShapeWeights, 3, 48, SeenSign.values.length + 1);

/// Looks for all signs besides the limits. A pure function, so it can run in an isolate.
/// Of places that lie in each other only the surest is told.
List<ShapeLook> lookAtShapes(CameraFrame frame) {
  final all = <ShapeLook>[];
  for (final at in findSignShapes(frame)) {
    final x = _net.read(colourPatch(frame, at));
    if (x[0] > .5) continue;
    var best = 1;
    for (var k = 2; k < x.length; k++) {
      if (x[k] > x[best]) best = k;
    }
    all.add((at: at, sign: SeenSign.values[best - 1], sure: x[best], chance: 1 - x[0]));
  }
  all.sort((a, b) => b.sure.compareTo(a.sure));
  final kept = <ShapeLook>[];
  for (final l in all) {
    final near = kept.any((k) => (k.at.x - l.at.x).abs() < k.at.radius && (k.at.y - l.at.y).abs() < k.at.radius);
    if (!near) kept.add(l);
  }
  return kept;
}
