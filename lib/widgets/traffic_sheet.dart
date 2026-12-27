import 'package:material_ui/material_ui.dart';

import '../services/format.dart';
import '../texts.dart';
import '../texts_accident.dart';
import '../texts_jam.dart';
import '../texts_screen.dart';
import '../texts_voice_ahead.dart';
import '../traffic_models.dart';
import 'app_theme.dart';
import 'traffic_symbols.dart';

String trafficTitle(TrafficKind kind) => switch (kind) {
  TrafficKind.roadworks => Texts.roadworks,
  TrafficKind.closure => Texts.closure,
  TrafficKind.accident => AccidentTexts.titleAccident,
  TrafficKind.hazard => JamTexts.warning(null),
  TrafficKind.jam => Texts.jam,
};

/// The heading of one report: it says more than the kind where the report does.
String trafficHeading(TrafficEvent e) => e.accident
    ? (e.kind == TrafficKind.jam ? AccidentTexts.titleJamAccident : AccidentTexts.titleAccident)
    : e.kind == TrafficKind.hazard
    ? JamTexts.warning(e.cause)
    : trafficTitle(e.kind);

/// What a screen reader says for a report on the map.
String trafficSemantics(TrafficEvent e) => [trafficHeading(e), if (e.road.isNotEmpty) e.road].join(', ');

/// "Seit 14:43" for today, else with the date: "Seit 9.9., 14:43". The API
/// gives other time zones, shown is the time of the phone.
String sinceText(DateTime start, DateTime now) {
  final t = start.toLocal();
  final today = t.year == now.year && t.month == now.month && t.day == now.day;
  return ScreenTexts.since(today ? '' : '${t.day}.${t.month}., ', formatClock(t));
}

/// Details of one report. [updated] is when the data was fetched.
Future<void> showTrafficSheet(
  BuildContext context,
  RouteTrafficEvent report, {
  required double along,
  DateTime? updated,
}) {
  final e = report.event;
  final distance = report.alongStart - along;
  return showModalBottomSheet<void>(
    context: context,
    constraints: const BoxConstraints(maxWidth: 420),
    builder: (_) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                TrafficSymbol(kind: e.accident ? TrafficKind.accident : e.kind),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(trafficHeading(e), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text([e.road, if (e.subtitle.isNotEmpty) e.subtitle].join(' · '), style: const TextStyle(fontSize: 16)),
            if (distance > 0)
              Text(
                AheadVoiceTexts.listDistance(formatDistance(distance)),
                style: TextStyle(fontSize: 16, color: context.linkColor),
              ),
            if (e.kind == TrafficKind.jam)
              Text(JamTexts.sheet(report.length, e.delayMinutes), style: const TextStyle(fontSize: 16)),
            if (e.start != null)
              Text(sinceText(e.start!, DateTime.now()), style: TextStyle(fontSize: 16, color: context.softTextColor)),
            const SizedBox(height: 8),
            Text(
              e.description.isEmpty ? ScreenTexts.noDetails : e.description,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15),
            ),
            const SizedBox(height: 8),
            Text(
              [
                trafficAttribution,
                if (updated != null) '${Texts.sheetUpdated}: ${formatClock(updated)}',
                Texts.disclaimerShort,
              ].join(' · '),
              style: TextStyle(fontSize: 12, color: context.softTextColor),
            ),
            const SizedBox(height: 8),
            Builder(
              builder: (ctx) => OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                onPressed: () => Navigator.pop(ctx),
                child: const Text(Texts.close),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
