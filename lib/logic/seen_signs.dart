import '../services/sign_reader/seen_sign.dart';
import '../services/sign_reader/sign_reader.dart' show Seen;
import '../texts.dart';
import '../texts_length.dart';
import '../texts_camera.dart';
import 'game/sign_kind.dart';
import 'voice_command.dart';

/// What a sign the camera knows is called in the list of the signs; null for those
/// that are more than a sign in the list.
SignKind? kindOf(SeenSign sign) => switch (sign) {
  SeenSign.noOvertaking => SignKind.noOvertaking,
  SeenSign.noOvertakingTrucks => SignKind.noOvertakingTrucks,
  SeenSign.priority => SignKind.priority,
  SeenSign.priorityRoad => SignKind.priorityRoad,
  SeenSign.giveWay => SignKind.giveWay,
  SeenSign.stop => SignKind.stop,
  SeenSign.noEntry => SignKind.noEntry,
  SeenSign.danger => SignKind.danger,
  SeenSign.curveLeft => SignKind.curveLeft,
  SeenSign.curveRight => SignKind.curveRight,
  SeenSign.doubleCurve => SignKind.doubleCurveLeft,
  SeenSign.unevenRoad => SignKind.unevenRoad,
  SeenSign.skid => SignKind.skid,
  SeenSign.narrowRight => SignKind.narrowRight,
  SeenSign.trafficLight => SignKind.trafficLight,
  SeenSign.pedestrians => SignKind.pedestrians,
  SeenSign.children => SignKind.children,
  SeenSign.ice => SignKind.slippery,
  SeenSign.wildlife => SignKind.wildlife,
  SeenSign.allEnd => SignKind.allEnd,
  SeenSign.roundabout => SignKind.roundabout,
  SeenSign.noOvertakingEnd => SignKind.noOvertakingEnd,
  SeenSign.noOvertakingTrucksEnd => SignKind.noOvertakingTrucksEnd,
  SeenSign.roadworks || SeenSign.limitEnd => null,
};

/// Its name for the driver.
String seenName(Seen what) => switch (what) {
  (kmh: final kmh?, sign: _) => CameraTexts.limit(kmh),
  (kmh: _, sign: SeenSign.roadworks) => Texts.roadworks,
  (kmh: _, sign: final sign?) => kindOf(sign)?.label ?? LengthTexts.limitEnd,
  _ => '',
};

/// What the driver would say at this sign. The end of all bans is the end of the
/// roadworks the car is in, too: they have no sign of their own for it.
List<VoiceCommand> commandsFor(Seen what, {required bool inRoadworks}) => switch (what) {
  (kmh: final kmh?, sign: _) => [SetLimit(kmh)],
  (kmh: _, sign: SeenSign.roadworks) => [if (!inRoadworks) const StartRoadworks(null)],
  (kmh: _, sign: SeenSign.limitEnd) => const [LiftLimit()],
  (kmh: _, sign: SeenSign.allEnd) => [
    if (inRoadworks) const EndRoadworks(),
    const ReportSigns([SignKind.allEnd]),
  ],
  (kmh: _, sign: final sign?) => [
    ReportSigns([kindOf(sign)!]),
  ],
  _ => const [],
};
