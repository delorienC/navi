import '../services/road_class.dart';
import 'game/road_sign.dart';
import 'game/sign_spots.dart';
import 'navi_controller.dart';

/// The signs of the game in the list when it has [places] for them.
List<SignSpot> listedSpots(NaviController c, int places) {
  final me = c.me;
  if (me == null || places <= 0) return const [];
  return c.game.spotsNear(
    me,
    c.heading,
    inTown: c.limits.inTown,
    max: places,
    before: c.limits.roadClass == RoadClass.motorway ? showBeforeOnMotorway : null,
    onWay: c.way.ahead,
  );
}
