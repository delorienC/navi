import 'package:material_ui/material_ui.dart';

import '../services/format.dart';
import '../texts.dart';
import '../texts_accident.dart';
import '../texts_jam.dart';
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

/// Details of one report. [updated] is when the data was fetched.
Future<void> showTrafficSheet(BuildContext context, RouteTrafficEvent report,
    {required double along, DateTime? updated}) {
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
            Row(children: [
              TrafficSymbol(kind: e.accident ? TrafficKind.accident : e.kind),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                    e.accident
                        ? (e.kind == TrafficKind.jam ? AccidentTexts.titleJamAccident : AccidentTexts.titleAccident)
                        : e.kind == TrafficKind.hazard
                            ? JamTexts.warning(e.cause)
                            : trafficTitle(e.kind),
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
              ),
            ]),
            const SizedBox(height: 10),
            Text([e.road, if (e.subtitle.isNotEmpty) e.subtitle].join(' · '),
                style: const TextStyle(fontSize: 16)),
            if (distance > 0)
              Text('in ${formatDistance(distance)}',
                  style: TextStyle(fontSize: 16, color: context.linkColor)),
            if (e.kind == TrafficKind.jam)
              Text(JamTexts.sheet(report.length, e.delayMinutes), style: const TextStyle(fontSize: 16)),
            if (e.start != null)
              Text('Seit ${formatClock(e.start!)}',
                  style: TextStyle(fontSize: 16, color: context.softTextColor)),
            const SizedBox(height: 8),
            Text(e.description.isEmpty ? 'Keine weiteren Angaben.' : e.description,
                maxLines: 4, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15)),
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
