import 'package:material_ui/material_ui.dart';

import '../texts.dart';
import '../traffic_models.dart';
import 'drive_hint_badge.dart';
import 'palette.dart';
import 'traffic_symbols.dart';

/// What the colours and symbols on the map mean.
Future<void> showLegend(BuildContext context, {required bool trafficUnavailable}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 360),
    builder: (_) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(Texts.legendTitle,
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
            _row(_line(routeBlue, 8), Texts.legendRoute),
            _row(_line(const Color(0xFF9AA0A6), 6), Texts.legendAlternative),
            _row(const TrafficSymbol(kind: TrafficKind.jam), Texts.legendJam),
            _row(const TrafficSymbol(kind: TrafficKind.roadworks), Texts.roadworks),
            _row(const TrafficSymbol(kind: TrafficKind.closure), Texts.closure),
            _row(_limitSign(), Texts.legendSpeedLimit),
            _row(_manualSign(), Texts.legendManualSigns),
            _row(const DriveHintBadge(hint: DriveHint.curve, size: 40, pulse: false), Texts.legendCurve),
            _row(const DriveHintBadge(hint: DriveHint.brake, size: 40, pulse: false), Texts.legendBrake),
            const Text(Texts.legendSensorNote, style: TextStyle(color: neutralGrey)),
            _row(
              Container(width: 36, height: 14, color: const Color(0xFFCDB1B6)),
              Texts.legendMotorway,
            ),
            const SizedBox(height: 4),
            const Text(Texts.trafficOnlyMotorways, style: TextStyle(color: neutralGrey)),
            if (trafficUnavailable)
              const Text(Texts.trafficUnavailable, style: TextStyle(color: neutralGrey)),
            const Text(Texts.disclaimerShort, style: TextStyle(color: neutralGrey)),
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

Widget _row(Widget symbol, String text) {
  return ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 56),
    child: Row(children: [
      SizedBox(width: 44, child: Align(alignment: Alignment.centerLeft, child: symbol)),
      Expanded(child: Text(text, style: const TextStyle(fontSize: 16))),
    ]),
  );
}

Widget _line(Color color, double width) => Container(
      width: 36,
      height: width,
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(width)),
    );

Widget _limitSign() => Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(color: hazardRed, width: 4),
      ),
    );

/// The grey sign of the row at the bottom.
Widget _manualSign() => Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: const Color(0xFFF1F3F4),
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0xFFBDC1C6), width: 4),
      ),
    );
