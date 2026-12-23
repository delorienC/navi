import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../logic/block_report.dart';
import '../logic/navi_controller.dart';
import '../logic/road_report.dart';
import '../texts.dart';
import '../texts_local_route.dart';
import 'app_theme.dart';
import 'palette.dart';
import 'traffic_symbols.dart';
import '../traffic_models.dart';

/// How long the strip stays: longer while "Rückgängig" can be tapped.
const detourNoticeTime = Duration(seconds: 12);
const detourNoticeTimeShort = Duration(seconds: 6);

/// A distance for the strip: 50 m steps below a kilometre, else "1,2 km".
String exitDistanceText(double metres) {
  if (metres < 1000) return '${((metres / 50).round() * 50).clamp(50, 950)} m';
  return '${(metres / 1000).toStringAsFixed(1).replaceAll('.', ',')} km';
}

/// The text the strip shows for [notice].
String detourNoticeText(BlockNotice notice) => notice.accidentText ?? switch (notice.outcome) {
  BlockOutcome.rerouted => Texts.detourFound,
  BlockOutcome.exitDetour => _exitText(notice),
  BlockOutcome.noExit => Texts.detourExitNoneShort,
  BlockOutcome.noDetour => Texts.detourNoneShort,
  BlockOutcome.failed => Texts.detourOffline,
  BlockOutcome.tooClose => Texts.detourTooClose,
  BlockOutcome.noWayRound => LocalRouteTexts.noWayRound,
  BlockOutcome.notNavigating => '',
};

String _exitText(BlockNotice n) {
  final metres = n.exitDistance;
  if (metres == null) return Texts.detourExitNoRef;
  final d = exitDistanceText(metres);
  final ref = n.exit?.ref, name = n.exit?.name;
  if (ref != null) return Texts.detourExitRef(ref, d);
  if (name != null && name.length <= 12) return Texts.detourExitName(name, d);
  return Texts.detourExit(d);
}

/// What a screen reader says for [notice].
String detourNoticeLabel(BlockNotice n) {
  if (n.accident) return detourNoticeText(n);
  if (n.outcome == BlockOutcome.noWayRound) return LocalRouteTexts.noWayRoundSemantics;
  final metres = n.exitDistance;
  if (n.outcome != BlockOutcome.exitDetour || metres == null) return detourNoticeText(n);
  return Texts.detourExitSemantics(exitDistanceText(metres), ref: n.exit?.ref, name: n.exit?.name, closure: n.kind == ReportKind.closure);
}

/// The strip under the banner after a closure or a jam: what came of it, and
/// "Rückgängig" while the report can still be taken back. It goes after
/// [detourNoticeTime]; it shows nothing when there is no notice.
class DetourNotice extends StatefulWidget {
  final NaviController controller;

  const DetourNotice({super.key, required this.controller});

  @override
  State<DetourNotice> createState() => _DetourNoticeState();
}

class _DetourNoticeState extends State<DetourNotice> {
  Timer? _timer;
  BlockNotice? _timed;

  void _arm(BlockNotice? n) {
    if (identical(n, _timed)) return;
    _timed = n;
    _timer?.cancel();
    _start();
  }

  void _start() {
    _timer?.cancel();
    final n = _timed;
    if (n == null) return;
    final time = n.reportId != null || n.undo != null ? detourNoticeTime : detourNoticeTimeShort;
    _timer = Timer(time, widget.controller.reporter.dismissNotice);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final n = widget.controller.reporter.notice;
        _arm(n);
        if (n == null || n.outcome == BlockOutcome.notNavigating) {
          return const SizedBox.shrink();
        }
        final good =
            n.outcome == BlockOutcome.rerouted ||
            n.outcome == BlockOutcome.exitDetour;
        final id = n.reportId;
        final text = detourNoticeText(n);
        return Semantics(
          liveRegion: true,
          container: true,
          label: detourNoticeLabel(n),
          child: Listener(
            // The strip stays while a finger rests on it.
            onPointerDown: (_) => _timer?.cancel(),
            onPointerUp: (_) => _start(),
            onPointerCancel: (_) => _start(),
            child: Material(
              key: const ValueKey('detour-notice'),
              elevation: 4,
              color: good ? context.panelColor : calmAmber,
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(children: [
                      if (n.accident) ...[
                        const ExcludeSemantics(child: TrafficSymbol(kind: TrafficKind.accident, size: 28)),
                        const SizedBox(width: 12),
                      ],
                      Expanded(
                        child: Text(
                          text,
                          key: const ValueKey('detour-text'),
                          style: TextStyle(
                            fontSize: 18,
                            color: good ? context.textColor : ink,
                          ),
                        ),
                      ),
                    ]),
                    if (id != null || n.undo != null)
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          key: const ValueKey('detour-undo'),
                          style: TextButton.styleFrom(
                            minimumSize: const Size(64, 48),
                          ),
                          onPressed: () => n.undo != null
                              ? n.undo!()
                              : widget.controller.reporter.undo(id!),
                          child: const Text(
                            Texts.detourUndo,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
