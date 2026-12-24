import 'package:material_ui/material_ui.dart';

import 'package:latlong2/latlong.dart';

import '../logic/own_marks.dart';
import '../logic/provided_signs.dart';
import '../logic/time_window.dart';
import '../logic/voice_control.dart';
import '../texts.dart';
import '../texts_route_choice.dart';
import '../texts_scenic.dart';
import '../texts_accident.dart';
import '../texts_jam.dart';
import '../texts_commands.dart';
import '../texts_local_route.dart';
import '../texts_mic.dart';
import '../texts_own_marks.dart';
import '../traffic_models.dart';
import 'app_theme.dart';
import 'drive_hint_badge.dart';
import 'own_mark.dart';
import 'provided_sign.dart';
import 'town_sign.dart';
import '../texts_town.dart';
import 'tempo_sign.dart';
import '../logic/own_limit.dart';
import 'palette.dart';
import 'voice_commands_entry.dart';
import 'traffic_symbols.dart';

/// What the colours and symbols on the map mean.
Future<void> showLegend(
  BuildContext context, {
  required bool trafficUnavailable,
  VoiceControl? mic,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 360),
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              Texts.legendTitle,
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
            ),
            _row(_line(routeBlue, 8), Texts.legendRoute),
            _row(_line(const Color(0xFF9AA0A6), 6), Texts.legendAlternative),
            _row(const Icon(Icons.airline_seat_recline_normal), RouteChoiceTexts.legend),
            _row(const Icon(Icons.landscape), ScenicTexts.legend),
            _row(const TrafficSymbol(kind: TrafficKind.jam), Texts.legendJam),
            _row(const TrafficSymbol(kind: TrafficKind.hazard), JamTexts.legendWarning),
            _row(const TrafficSymbol(kind: TrafficKind.accident, size: 32), AccidentTexts.legendAccident),
            _row(
              const TrafficSymbol(kind: TrafficKind.roadworks),
              Texts.roadworks,
            ),
            _row(const TrafficSymbol(kind: TrafficKind.closure), Texts.closure),
            _row(_limitSign(), Texts.legendSpeedLimit),
            _row(_manualSign(), Texts.legendManualSigns),
            _row(_ownSign(), OwnMarkTexts.legend),
            _row(_timedSign(off: false), OwnMarkTexts.legendTimed),
            _row(_timedSign(off: true), OwnMarkTexts.legendTimedOff),
            _row(_endedSign(), OwnMarkTexts.legendEnded),
            _row(
              const ExcludeSemantics(child: ProvidedSignBoard(provided: ProvidedSign.limit(LatLng(0, 0), 70))),
              OwnMarkTexts.legendProvided,
            ),
            _row(const TownSign(width: 32), TownTexts.legendTown),
            _row(const TownSign(width: 32, ended: true), TownTexts.legendTownEnded),
            _row(const TownSign(width: 32), TownTexts.legendBorder),
            _row(
              const DriveHintBadge(
                hint: DriveHint.curve,
                size: 40,
                pulse: false,
              ),
              Texts.legendCurve,
            ),
            _row(
              const DriveHintBadge(
                hint: DriveHint.brake,
                size: 40,
                pulse: false,
              ),
              Texts.legendBrake,
            ),
            _note(ctx, Texts.legendSensorNote),
            _row(const Icon(Icons.smartphone, size: 20), LocalRouteTexts.legend),
            _row(const Icon(Icons.speed), Texts.legendSpeedometer),
            _row(const Icon(Icons.menu), Texts.legendMenu),
            _row(const Icon(Icons.mic), MicTexts.legend),
            _row(const Icon(Icons.stop_circle_outlined), Texts.legendEnd),
            _row(
              Container(
                width: 36,
                height: 14,
                decoration: BoxDecoration(
                  color: const Color(0xFFCDB1B6),
                  border: ctx.isDark ? Border.all(color: darkOutline) : null,
                ),
              ),
              Texts.legendMotorway,
            ),
            const SizedBox(height: 4),
            _note(ctx, Texts.trafficOnlyMotorways),
            if (trafficUnavailable) _note(ctx, Texts.trafficUnavailable),
            _note(ctx, Texts.disclaimerShort),
            _note(ctx, Texts.legendAppearance),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
              ),
              icon: const Icon(Icons.record_voice_over),
              label: const Text(CommandTexts.legendButton),
              onPressed: () => openVoiceCommands(ctx, mic: mic),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
              ),
              onPressed: () => Navigator.pop(ctx),
              child: const Text(Texts.close),
            ),
          ],
        ),
      ),
    ),
  );
}

Widget _note(BuildContext context, String text) =>
    Text(text, style: TextStyle(color: context.softTextColor));

Widget _row(Widget symbol, String text) {
  return ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 56),
    child: Row(
      children: [
        SizedBox(
          width: 44,
          child: Align(alignment: Alignment.centerLeft, child: symbol),
        ),
        Expanded(child: Text(text, style: const TextStyle(fontSize: 16))),
      ],
    ),
  );
}

Widget _line(Color color, double width) => Container(
  width: 36,
  height: width,
  decoration: BoxDecoration(
    color: color,
    borderRadius: BorderRadius.circular(width),
  ),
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

/// The sign of an own limit on the map, as an example.
Widget _ownSign() =>
    const ExcludeSemantics(child: OwnMarkSign(mark: OwnMark(LatLng(0, 0), 50)));

/// An own limit with hours as an example; [off]: its hours are not now.
Widget _timedSign({required bool off}) => ExcludeSemantics(
    child: SizedBox(
        height: 56,
        child: OverflowBox(
            maxHeight: 76,
            child: OwnMarkSign(
                // 0:00 to 23:59 holds all day, 0:00 to 0:01 almost never.
                mark: OwnMark(const LatLng(0, 0), 50,
                    window: off ? const TimeWindow(0, 1) : const TimeWindow(0, 1439))))));

/// The grey lifting sign that stands briefly after the own limit ended.
Widget _endedSign() => const ExcludeSemantics(
    child: IgnorePointer(
        child: TempoSign(
            sign: liftSign,
            state: TempoSignState.grey,
            diameter: 32,
            semanticsLabel: '',
            onTap: _noTap)));

void _noTap() {}
