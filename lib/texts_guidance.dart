/// Driving instructions, spoken and shown, and how distances and times are
/// written.
class GuidanceTexts {
  static const walk = 'Gehen';
  static const drive = 'Fahren';
  static const goOn = 'Weiter';

  // The drive begins in a car park or a yard.
  static const firstToStreet = 'Erst zur Straße';
  static const firstToStreetSpoken = 'Fahr erst zur Straße. Dort führe ich dich weiter.';

  // Where a manoeuvre goes.
  static const uTurn = 'wenden';
  static const sharpRight = 'scharf rechts abbiegen';
  static const turnRight = 'rechts abbiegen';
  static const slightRight = 'leicht rechts abbiegen';
  static const straightOn = 'geradeaus weiter';
  static const slightLeft = 'leicht links abbiegen';
  static const turnLeft = 'links abbiegen';
  static const sharpLeft = 'scharf links abbiegen';
  static const carryOn = 'weiter';
  static const right = 'rechts';
  static const left = 'links';

  static const _ordinals = ['erste', 'zweite', 'dritte', 'vierte', 'fünfte', 'sechste', 'siebte', 'achte'];
  static String ordinal(int n) => n >= 1 && n <= _ordinals.length ? _ordinals[n - 1] : '$n.';

  // Instructions.
  static String onRoad(String road) => ' auf $road';
  static String toward(String destinations) => ' Richtung $destinations';
  static String setOff(String road, {required bool onFoot}) {
    final verb = onFoot ? walk : drive;
    return road.isNotEmpty ? '$verb Sie los auf $road' : '$verb Sie los';
  }

  static const arrived = 'Ziel erreicht';
  static String arrivedAt(String side) => 'Ziel erreicht, es befindet sich $side';
  static const endOfRoad = 'Am Ende der Straße ';
  static String carryOnTo(String road) => '$goOn auf $road';
  static const goStraight = 'Geradeaus weiter';
  static String goStraightOn(String road) => 'Geradeaus weiter auf $road';
  static String turnAround(String onRoad) => 'Wenden$onRoad';
  static String merge(String side, String onRoad) =>
      side.isNotEmpty ? 'Nach $side einfädeln$onRoad' : 'Einfädeln$onRoad';
  static String onRamp(String side, String onRoad, String toward) =>
      side.isNotEmpty ? 'Auffahrt $side nehmen$onRoad$toward' : 'Auffahrt nehmen$onRoad$toward';
  static String offRamp(String side, String onRoad, String toward) =>
      side.isNotEmpty ? 'Ausfahrt $side nehmen$toward$onRoad' : 'Ausfahrt nehmen$toward$onRoad';
  static String fork(String side, String onRoad, String toward) =>
      side.isNotEmpty ? 'An der Gabelung $side halten$onRoad$toward' : 'An der Gabelung geradeaus$onRoad';
  static String roundaboutExit(String ordinal, String onRoad) => 'Im Kreisverkehr die $ordinal Ausfahrt nehmen$onRoad';
  static String enterRoundabout(String onRoad) => 'In den Kreisverkehr einfahren$onRoad';
  static String roundaboutTurn(String direction, String onRoad) => 'Am Kreisverkehr $direction$onRoad';
  static String leaveRoundabout(String onRoad) => 'Kreisverkehr verlassen$onRoad';
  static const followRoute = 'Der Route folgen';

  // Spoken while driving.
  static const routeStarted = 'Route gestartet';
  static const reachGoal = 'erreichen Sie Ihr Ziel';
  static String startThen(String start, String then) => '$start. Dann nach $then';
  static String andThen(String next) => ', danach $next';
  static String inDistance(String distance, String what) => 'In $distance $what';

  /// Sentence starts that are written small in the middle of a sentence; road
  /// names keep their capital.
  static const lowerStarts = ['Im ', 'Am ', 'An ', 'In '];
  static const lowerWords = {
    'Rechts',
    'Links',
    'Leicht',
    'Scharf',
    'Geradeaus',
    'Wenden',
    goOn,
    'Nach',
    'Einfädeln',
    drive,
    walk,
  };

  // Distances, times and sizes.
  static String metres(int m) => '$m m';
  static String km(String number) => '$number km';
  static const oneKilometreSpoken = 'einem Kilometer';
  static String kilometresSpoken(String number) => '$number Kilometern';
  static const underAMinute = '< 1 Min.';
  static String minutes(int m) => '$m Min.';
  static String hours(int h) => '$h Std.';
  static String hoursMinutes(int h, int m) => '$h Std. $m Min.';
  static String megabytes(int mb) => '$mb MB';
}
