import 'package:material_ui/material_ui.dart';

import '../logic/navi_controller.dart';
import '../logic/road_report.dart';
import '../texts.dart';
import '../traffic_models.dart';
import 'breathe.dart';
import 'palette.dart';
import 'traffic_symbols.dart';

/// Size of a report on the map (Susi).
const double reportMarkerSize = 44;

String reportSemantics(RoadReport r) => switch (r.kind) {
      ReportKind.roadworks when r.end != null => r.kmh == null
          ? Texts.roadworksOnMapEndedNoLimit
          : Texts.roadworksOnMapEndedSemantics('${r.kmh}'),
      ReportKind.roadworks =>
        r.kmh == null ? Texts.roadworksOnMapNoLimit : Texts.roadworksOnMapSemantics('${r.kmh}'),
      ReportKind.closure => Texts.closureOnMapSemantics,
      ReportKind.jam => Texts.jamOnMapSemantics,
    };

/// A report of the driver on the map: roadworks as a warning triangle (with
/// the limit as a small sign), closure and jam as discs. [blinking] makes the
/// roadworks breathe: the map says something else.
class ReportMarker extends StatelessWidget {
  final RoadReport report;
  final bool blinking;
  final VoidCallback onTap;

  const ReportMarker({super.key, required this.report, required this.onTap, this.blinking = false});

  Widget _disc(Color color, Widget child) => DecoratedBox(
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: const [BoxShadow(blurRadius: 3, color: Colors.black38)],
        ),
        child: Center(child: child),
      );

  @override
  Widget build(BuildContext context) {
    final r = report;
    final symbol = switch (r.kind) {
      ReportKind.roadworks => Stack(clipBehavior: Clip.none, children: [
          const Center(child: TrafficSymbol(kind: TrafficKind.roadworks, size: reportMarkerSize - 6)),
          if (r.kmh != null)
            Positioned(
              right: -2,
              top: -2,
              child: Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: hazardRed, width: 2.5),
                ),
                child: Text('${r.kmh}',
                    style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: ink)),
              ),
            ),
        ]),
      ReportKind.closure => _disc(
          hazardRed, Container(width: reportMarkerSize * 0.5, height: 6, color: Colors.white)),
      ReportKind.jam => _disc(hazardRedDark, const Icon(Icons.traffic, color: Colors.white, size: 24)),
    };
    return Semantics(
      button: true,
      label: reportSemantics(r),
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Breathe(active: blinking, low: 0.5, child: symbol),
      ),
    );
  }
}

/// Asks whether a report is to be lifted; "Aufheben" lifts it, and with
/// roadworks the own limit goes with it.
Future<void> askLiftReport(BuildContext context, NaviController c, RoadReport r) async {
  final yes = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(r.kind == ReportKind.roadworks ? Texts.roadworksLiftAsk : Texts.detourRemove),
      content: Text(reportSemantics(r)),
      actions: [
        TextButton(
          style: TextButton.styleFrom(minimumSize: const Size(120, 56)),
          onPressed: () => Navigator.of(d).pop(false),
          child: const Text(Texts.roadworksLiftNo),
        ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(120, 56)),
          onPressed: () => Navigator.of(d).pop(true),
          child: const Text(Texts.roadworksLiftYes),
        ),
      ],
    ),
  );
  if (yes != true) return;
  if (r.kind == ReportKind.roadworks) {
    c.reports.remove(r.id);
    c.limits.release();
  } else {
    await c.reporter.undo(r.id);
  }
}
