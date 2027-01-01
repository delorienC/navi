import '../services/sign_reader/sign_plate.dart';
import 'seen_signs.dart';
import 'sign_reading.dart';
import 'time_window.dart';
import 'trip_what.dart';

enum SignArrow { left, right }

/// What the driver has added to a sign on the check page: what else stands on its post.
class SignExtra {
  /// Another sign below it.
  final TripWhat? second;

  /// The hours in which it holds.
  final TimeWindow? hours;

  /// Metres: how far it holds, and how far behind the sign it begins.
  final int? length, begins;

  final SignArrow? arrow;
  final bool wet, lorries;

  const SignExtra({
    this.second,
    this.hours,
    this.length,
    this.begins,
    this.arrow,
    this.wet = false,
    this.lorries = false,
  });

  /// What was read already, for the driver to go on from.
  factory SignExtra.of(SignReading? reading) => switch (reading?.plate) {
    (kind: PlateKind.length, :final value) => SignExtra(length: value),
    (kind: PlateKind.distance, :final value) => SignExtra(begins: value),
    (kind: PlateKind.hours, value: _) => SignExtra(hours: hoursOf(reading!.plate)),
    (kind: PlateKind.wet, value: _) => const SignExtra(wet: true),
    (kind: PlateKind.lorries, value: _) => const SignExtra(lorries: true),
    (kind: PlateKind.left, value: _) => const SignExtra(arrow: SignArrow.left),
    (kind: PlateKind.right, value: _) => const SignExtra(arrow: SignArrow.right),
    _ => const SignExtra(),
  };

  bool get isEmpty =>
      second == null && hours == null && length == null && begins == null && arrow == null && !wet && !lorries;

  /// The plate to remember at the place, as the camera would have read it: one that says
  /// that the sign is not simply for this road. Null for none.
  SignPlate? get elsewhere => lorries
      ? (kind: PlateKind.lorries, value: 0)
      : switch (arrow) {
          SignArrow.left => (kind: PlateKind.left, value: 0),
          SignArrow.right => (kind: PlateKind.right, value: 0),
          null => wet ? (kind: PlateKind.wet, value: 0) : null,
        };

  Map<String, Object?> toJson() => {
    'second': ?second?.toJson(),
    'hours': ?hours?.toJson(),
    'length': ?length,
    'begins': ?begins,
    'arrow': ?arrow?.name,
    if (wet) 'wet': true,
    if (lorries) 'lorries': true,
  };

  static SignExtra? fromJson(Object? v) => v is! Map
      ? null
      : SignExtra(
          second: TripWhat.fromJson(v['second']),
          hours: TimeWindow.fromJson(v['hours']),
          length: v['length'] as int?,
          begins: v['begins'] as int?,
          arrow: SignArrow.values.asNameMap()[v['arrow']],
          wet: v['wet'] == true,
          lorries: v['lorries'] == true,
        );
}
