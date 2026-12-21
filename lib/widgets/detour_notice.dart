import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../logic/block_report.dart';
import '../logic/navi_controller.dart';
import '../texts.dart';
import 'app_theme.dart';
import 'palette.dart';

/// How long the strip stays.
const detourNoticeTime = Duration(seconds: 8);

/// The text the strip shows for [notice].
String detourNoticeText(BlockNotice notice) => switch (notice.outcome) {
      BlockOutcome.rerouted => Texts.detourFound,
      BlockOutcome.noDetour => '${Texts.detourNone}. ${Texts.detourNoneBody}',
      BlockOutcome.failed => Texts.detourOffline,
      BlockOutcome.tooClose => Texts.detourTooClose,
      BlockOutcome.notNavigating => '',
    };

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
    if (n != null) _timer = Timer(detourNoticeTime, widget.controller.reporter.dismissNotice);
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
        if (n == null || n.outcome == BlockOutcome.notNavigating) return const SizedBox.shrink();
        final good = n.outcome == BlockOutcome.rerouted;
        final id = n.reportId;
        final text = detourNoticeText(n);
        return Semantics(
          liveRegion: true,
          container: true,
          label: text,
          child: Material(
            key: const ValueKey('detour-notice'),
            elevation: 4,
            color: good ? context.panelColor : calmAmber,
            borderRadius: BorderRadius.circular(16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Padding(
                padding: const EdgeInsets.only(left: 16, right: 4),
                child: Row(children: [
                  Expanded(
                    child: Text(text,
                        style: TextStyle(fontSize: 16, color: good ? context.textColor : ink)),
                  ),
                  if (id != null)
                    TextButton(
                      key: const ValueKey('detour-undo'),
                      style: TextButton.styleFrom(minimumSize: const Size(64, 48)),
                      onPressed: () => widget.controller.reporter.undo(id),
                      child: const Text(Texts.detourUndo),
                    ),
                ]),
              ),
            ),
          ),
        );
      },
    );
  }
}
