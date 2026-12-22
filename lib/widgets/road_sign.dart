import 'package:material_ui/material_ui.dart';

import 'road_sign_pictograms.dart';

/// The signs of the game, drawn after the official German traffic signs.
enum SignFace {
  priorityRoad,
  priorityRoadEnd,
  priority,
  giveWay,
  stop,
  rightBeforeLeft,
  trafficLight,
  roundabout,
  crossing,
  noOvertaking,
  noOvertakingEnd,
  oneWay,
  noEntry,
  children,
  wildlife,
  railCrossing,
  curve,
  slippery,
  slopeUp,
  slopeDown,
  motorway,
  motorwayEnd,
  expressway,
  expresswayEnd,
  calmZone,
  calmZoneEnd,
  zone30,
  zone30End,
  parking,
  fuel,
}

/// One sign, [size] dp wide and high. Without [label] it is silent for screen
/// readers, for places that name it themselves.
class RoadSign extends StatelessWidget {
  final SignFace face;
  final double size;
  final String? label;

  const RoadSign({super.key, required this.face, this.size = 48, this.label});

  @override
  Widget build(BuildContext context) {
    final sign = SizedBox.square(dimension: size, child: CustomPaint(painter: RoadSignPainter(face)));
    final text = label;
    if (text == null) return ExcludeSemantics(child: sign);
    return Semantics(label: text, image: true, excludeSemantics: true, child: sign);
  }
}

/// Paints a sign in a field of 100 x 100 units.
class RoadSignPainter extends CustomPainter {
  final SignFace face;

  const RoadSignPainter(this.face);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100, size.height / 100);
    final warning = _warnings[face];
    if (warning != null) {
      paintWarningTriangle(canvas);
      warning(canvas);
    } else {
      _others[face]!(canvas);
    }
    canvas.restore();
  }

  /// The pictures inside the red triangle.
  static final _warnings = <SignFace, void Function(Canvas)>{
    SignFace.priority: paintPriorityArrow,
    SignFace.rightBeforeLeft: paintCross,
    SignFace.trafficLight: paintLights,
    SignFace.children: paintChildren,
    SignFace.wildlife: paintDeer,
    SignFace.railCrossing: paintTrain,
    SignFace.curve: paintCurve,
    SignFace.slippery: paintSnowflake,
    SignFace.slopeUp: (c) => paintSlope(c, up: true),
    SignFace.slopeDown: (c) => paintSlope(c, up: false),
  };

  /// All other signs.
  static final _others = <SignFace, void Function(Canvas)>{
    SignFace.priorityRoad: (c) => paintDiamond(c, ended: false),
    SignFace.priorityRoadEnd: (c) => paintDiamond(c, ended: true),
    SignFace.giveWay: paintGiveWay,
    SignFace.stop: paintStop,
    SignFace.roundabout: paintRoundabout,
    SignFace.crossing: paintCrossing,
    SignFace.noOvertaking: (c) => paintOvertaking(c, ended: false),
    SignFace.noOvertakingEnd: (c) => paintOvertaking(c, ended: true),
    SignFace.oneWay: paintOneWay,
    SignFace.noEntry: paintNoEntry,
    SignFace.motorway: (c) => paintMotorway(c, ended: false),
    SignFace.motorwayEnd: (c) => paintMotorway(c, ended: true),
    SignFace.expressway: (c) => paintExpressway(c, ended: false),
    SignFace.expresswayEnd: (c) => paintExpressway(c, ended: true),
    SignFace.calmZone: (c) => paintCalmArea(c, ended: false),
    SignFace.calmZoneEnd: (c) => paintCalmArea(c, ended: true),
    SignFace.zone30: (c) => paintZone(c, ended: false),
    SignFace.zone30End: (c) => paintZone(c, ended: true),
    SignFace.parking: paintParking,
    SignFace.fuel: paintFuel,
  };

  @override
  bool shouldRepaint(RoadSignPainter old) => old.face != face;
}
