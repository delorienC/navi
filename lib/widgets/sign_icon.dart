import 'package:material_ui/material_ui.dart';

import '../logic/game/sign_kind.dart';
import '../texts_screen.dart';
import 'sign_icon_more.dart';
import 'sign_icon_pictures.dart';

/// A sign of the game after the official German traffic sign, [size] dp wide
/// and high. Without [label] it is silent for screen
/// readers, for places that name it themselves.
class SignIcon extends StatelessWidget {
  final SignKind kind;
  final double size;
  final String? label;

  const SignIcon({super.key, required this.kind, this.size = 48, this.label});

  @override
  Widget build(BuildContext context) {
    final sign = SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: SignIconPainter(kind)),
    );
    final text = label;
    if (text == null) return ExcludeSemantics(child: sign);
    return Semantics(label: text, image: true, excludeSemantics: true, child: sign);
  }
}

/// Paints a sign in a field of 100 x 100 units.
class SignIconPainter extends CustomPainter {
  final SignKind kind;

  const SignIconPainter(this.kind);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100, size.height / 100);
    final warning = _warnings[kind];
    if (kind == SignKind.digitalSign) {
      paintDigitalSign(canvas, named: size.width >= 40);
      canvas.restore();
      return;
    }
    if (warning != null) {
      paintWarningTriangle(canvas);
      warning(canvas);
    } else if (size.width < 40 && _small[kind] != null) {
      _small[kind]!(canvas);
    } else {
      _others[kind]!(canvas);
    }
    canvas.restore();
  }

  /// The pictures inside the red triangle.
  static final _warnings = <SignKind, void Function(Canvas)>{
    SignKind.priority: paintPriorityArrow,
    SignKind.rightBeforeLeft: paintCross,
    SignKind.trafficLight: paintLights,
    SignKind.children: paintChildren,
    SignKind.wildlife: paintDeer,
    SignKind.railCrossing: paintTrain,
    SignKind.curve: paintCurve,
    SignKind.slippery: paintSnowflake,
    SignKind.uphill: (c) => paintSlope(c, up: true),
    SignKind.downhill: (c) => paintSlope(c, up: false),
    SignKind.skid: paintSkid,
    SignKind.danger: paintDanger,
    SignKind.rockfall: paintRockfall,
    SignKind.oncoming: paintOncoming,
    SignKind.pedestrians: paintWalker,
    SignKind.narrow: paintNarrow,
    SignKind.narrowRight: paintNarrowRight,
    SignKind.narrowLeft: mirrored(paintNarrowRight),
    SignKind.curveRight: paintBend,
    SignKind.curveLeft: mirrored(paintBend),
    SignKind.doubleCurveRight: paintDoubleBend,
    SignKind.doubleCurveLeft: mirrored(paintDoubleBend),
    SignKind.jamDanger: paintJam,
    SignKind.unevenRoad: paintBumps,
    SignKind.chippings: paintChippings,
  };

  /// All other signs.
  static final _others = <SignKind, void Function(Canvas)>{
    SignKind.priorityRoad: (c) => paintDiamond(c, ended: false),
    SignKind.priorityRoadEnd: (c) => paintDiamond(c, ended: true),
    SignKind.giveWay: paintGiveWay,
    SignKind.stop: paintStop,
    SignKind.trafficLightHere: paintLightItself,
    SignKind.roundabout: paintRoundabout,
    SignKind.zebra: paintCrossing,
    SignKind.noOvertaking: (c) => paintOvertaking(c, ended: false),
    SignKind.noOvertakingEnd: (c) => paintOvertaking(c, ended: true),
    SignKind.noOvertakingTrucks: (c) => paintOvertaking(c, ended: false, truck: true),
    SignKind.noOvertakingTrucksEnd: (c) => paintOvertaking(c, ended: true, truck: true),
    SignKind.allEnd: paintAllEnd,
    SignKind.oneWay: paintOneWay,
    SignKind.noEntry: paintNoEntry,
    SignKind.motorway: (c) => paintMotorway(c, ended: false),
    SignKind.motorwayEnd: (c) => paintMotorway(c, ended: true),
    SignKind.motorRoad: (c) => paintExpressway(c, ended: false),
    SignKind.motorRoadEnd: (c) => paintExpressway(c, ended: true),
    SignKind.calmZone: (c) => paintCalmArea(c, ended: false),
    SignKind.calmZoneEnd: (c) => paintCalmArea(c, ended: true),
    SignKind.zone30: (c) => paintZone(c, ended: false),
    SignKind.zone30End: (c) => paintZone(c, ended: true),
    SignKind.parking: paintParking,
    SignKind.fuel: paintFuel,
    SignKind.noUTurn: paintNoUTurn,
    SignKind.greenArrow: paintGreenArrow,
    SignKind.plateRight: paintPlateArrow,
    SignKind.plateLeft: mirrored(paintPlateArrow),
    SignKind.plateDangerRight: paintPlateBend,
    SignKind.plateDangerLeft: mirrored(paintPlateBend),
    SignKind.plateChippings: paintPlateChippings,
    SignKind.parkingDisc: paintParkingDisc,
    SignKind.parkingDisc2h: (c) => paintParkingDisc(c, hours: ScreenTexts.twoHours),
  };

  /// Plates whose words are too small to read below 40 dp.
  static final _small = <SignKind, void Function(Canvas)>{
    SignKind.plateChippings: (c) => paintPlateChippings(c, small: true),
    SignKind.parkingDisc2h: (c) => paintParkingDisc(c, hours: '2', small: true),
  };

  @override
  bool shouldRepaint(SignIconPainter old) => old.kind != kind;
}
