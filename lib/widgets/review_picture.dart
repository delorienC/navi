import 'package:material_ui/material_ui.dart';

import '../logic/own_limit.dart';
import '../logic/trip_review.dart';
import '../texts_review.dart';
import 'palette.dart';
import 'sign_icon.dart';
import 'speed_widgets.dart';
import 'tempo_sign.dart';
import 'town_sign.dart';

/// The name of [what] on the check page.
String whatName(TripWhat what, {bool noted = false}) => switch (what.kind) {
  TripKind.sign => what.signKind!.label,
  TripKind.limit => ReviewTexts.limit(what.limit!),
  TripKind.town => what.townStart ? ReviewTexts.town : ReviewTexts.townEnd,
  TripKind.works => noted ? ReviewTexts.worksNoted : ReviewTexts.works,
  TripKind.unclear || TripKind.asked || TripKind.gone || TripKind.aside => ReviewTexts.unclear,
};

/// [what] as a sign of [size] dp; silent for screen readers.
class ReviewPicture extends StatelessWidget {
  final TripWhat what;
  final double size;

  const ReviewPicture(this.what, {super.key, required this.size});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox.square(
      dimension: size,
      child: Center(child: _picture()),
    ),
  );

  Widget _picture() {
    switch (what.kind) {
      case TripKind.sign:
        return SignIcon(kind: what.signKind!, size: size);
      case TripKind.limit:
        if (what.limit != liftSign) return SpeedLimitSign(kmh: what.limit!, size: size);
        return IgnorePointer(
          child: TempoSign(
            sign: liftSign,
            state: TempoSignState.grey,
            diameter: size,
            semanticsLabel: '',
            onTap: () {},
          ),
        );
      case TripKind.town:
        return TownSign(width: size, ended: !what.townStart);
      case TripKind.works:
        return _disc(Icons.construction, warnAmber);
      case TripKind.unclear || TripKind.asked || TripKind.gone || TripKind.aside:
        return _disc(Icons.question_mark, Colors.white);
    }
  }

  Widget _disc(IconData icon, Color color) => Container(
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: color,
      border: Border.all(color: ink, width: size / 20),
    ),
    child: Center(
      child: Icon(icon, size: size * 0.6, color: ink),
    ),
  );
}
