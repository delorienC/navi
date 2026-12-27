import 'package:material_ui/material_ui.dart';

import '../logic/test_call_run.dart';
import '../logic/voice_control.dart';
import '../texts_test_call.dart';
import 'app_theme.dart';
import 'breathe.dart';
import 'palette.dart';

/// The button "Testansage starten" and the field below it that shows the three
/// states: waiting, positive, negative. The
/// place of the field is kept from the start, so the page does not jump.
class TestCallPanel extends StatelessWidget {
  final VoiceControl mic;
  const TestCallPanel({super.key, required this.mic});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: mic.testRun,
      builder: (context, _) {
        final state = mic.testRun.state;
        final waiting = state == TestCallState.waiting;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              label: TestCallTexts.buttonSemantics,
              excludeSemantics: true,
              button: true,
              enabled: !waiting,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                onPressed: waiting ? null : mic.startTestCall,
                icon: const Icon(Icons.mic),
                label: const Text(TestCallTexts.button, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ),
            ),
            const SizedBox(height: 8),
            ConstrainedBox(constraints: const BoxConstraints(minHeight: 56), child: _field(context, state)),
          ],
        );
      },
    );
  }

  Widget _field(BuildContext context, TestCallState state) {
    switch (state) {
      case TestCallState.idle:
        return const SizedBox(height: 56);
      case TestCallState.waiting:
        return Semantics(
          liveRegion: true,
          label: TestCallTexts.waitingSemantics,
          excludeSemantics: true,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: context.panelColor,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: routeBlue, width: 2),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Breathe(active: true, child: Icon(Icons.mic, color: routeBlue)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        TestCallTexts.waiting,
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: context.textColor),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: TestCallRun.wait,
                  builder: (_, v, _) => LinearProgressIndicator(value: v, color: routeBlue),
                ),
              ],
            ),
          ),
        );
      case TestCallState.positive:
        return _result(Icons.check_circle, TestCallTexts.positive, navGreen, null, TestCallTexts.positive);
      case TestCallState.negative:
        return _result(
          Icons.cancel,
          TestCallTexts.negative,
          hazardRed,
          TestCallTexts.negativeTip,
          TestCallTexts.negativeTipSemantics,
        );
    }
  }

  Widget _result(IconData icon, String text, Color fill, String? tip, String semantics) {
    return Semantics(
      liveRegion: true,
      label: semantics,
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(12)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: Colors.white),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    text,
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white),
                  ),
                ),
              ],
            ),
            if (tip != null) ...[
              const SizedBox(height: 8),
              Text(tip, style: const TextStyle(fontSize: 16, color: Colors.white)),
            ],
          ],
        ),
      ),
    );
  }
}
