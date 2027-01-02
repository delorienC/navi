import '../services/sign_reader/seen_sign.dart';
import '../services/sign_reader/sign_plate.dart';
import '../services/sign_reader/sign_reader.dart' show Seen;
import '../texts.dart';
import '../texts_length.dart';
import '../texts_camera.dart';
import 'game/sign_kind.dart';
import 'time_window.dart';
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

/// The hours on a plate, null for other plates.
TimeWindow? hoursOf(SignPlate? plate) {
  if (plate == null || plate.kind != PlateKind.hours) return null;
  int minutes(int hour) => hour % 24 * 60;
  final from = minutes(plate.value ~/ 100), to = minutes(plate.value % 100);
  return TimeWindow.valid(from, to) ? TimeWindow(from, to) : null;
}

/// Its name for the driver, with what the plate below it says.
String seenName(Seen what, [SignPlate? plate]) {
  final name = _nameOf(what), kmh = what.kmh, hours = hoursOf(plate);
  if (kmh != null && hours != null) return LengthTexts.limitName(kmh, hours.label);
  final ahead = beginsIn(what, plate);
  if (ahead != null) return CameraTexts.ahead(name, LengthTexts.shown(ahead));
  return switch (plate) {
    (kind: PlateKind.length, :final value) => CameraTexts.lasting(name, LengthTexts.shown(value)),
    (kind: PlateKind.distance, :final value) when _begins(what) => CameraTexts.ahead(name, LengthTexts.shown(value)),
    _ => name,
  };
}

/// Signs that stand before the place they tell of, if the plate says how far.
bool _begins(Seen what) => what.kmh != null || what.sign == SeenSign.roadworks || _tellsAhead(what);

bool _tellsAhead(Seen what) => switch (what.sign) {
  final sign? => switch (kindOf(sign)) {
    final kind? => kind.warns || kind == SignKind.giveWay || kind == SignKind.stop,
    null => false,
  },
  null => false,
};

/// A light has no length: "↑ 200 m ↑" below it was read wrongly and is how far it is.
bool _onePlace(Seen what) => what.sign != null && (kindOf(what.sign!)?.atOnePlace ?? false);

/// How far (m) ahead of the sign [what] is what it tells of, null if [plate] does not say.
int? beginsIn(Seen what, SignPlate? plate) => switch (plate) {
  (kind: PlateKind.distance, :final value) when _tellsAhead(what) => value,
  (kind: PlateKind.length, :final value) when _onePlace(what) && _tellsAhead(what) => value,
  _ => null,
};

String _nameOf(Seen what) => switch (what) {
  (kmh: final kmh?, sign: _) => CameraTexts.limit(kmh),
  (kmh: _, sign: SeenSign.roadworks) => Texts.roadworks,
  (kmh: _, sign: final sign?) => kindOf(sign)?.label ?? LengthTexts.limitEnd,
  _ => '',
};

/// What the driver would say at this sign. The end of all bans is the end of the
/// roadworks the car is in, too: they have no sign of their own for it. [plate]: what
/// stands below the sign; one for lorries only says nothing to this driver.
List<VoiceCommand> commandsFor(Seen what, {SignPlate? plate, required bool inRoadworks}) {
  final plain = _commandsFor(what, inRoadworks: inRoadworks), kmh = what.kmh;
  return switch (plate) {
    (kind: PlateKind.lorries, value: _) => const [],
    (kind: PlateKind.hours, value: _) when kmh != null => [SetLimit(kmh, hoursOf(plate))],
    (kind: PlateKind.length, :final value) when !_onePlace(what) => [
      for (final c in plain)
        if (c is StartRoadworks)
          StartRoadworks(null, value)
        else
          c is SetLimit || c is ReportSigns ? Lasting(c, value) : c,
    ],
    (kind: PlateKind.distance, :final value) when kmh != null => [Advance(SetLimit(kmh), value)],
    (kind: PlateKind.distance, :final value) when what.sign == SeenSign.roadworks => [RoadworksAhead(value)],
    _ => plain,
  };
}

List<VoiceCommand> _commandsFor(Seen what, {required bool inRoadworks}) => switch (what) {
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
