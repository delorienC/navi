import 'package:material_ui/material_ui.dart';

import '../logic/test_log.dart';
import '../texts_test_log.dart';
import 'map_menu.dart';
import 'palette.dart';

/// The switch of the test mode under "Sprachbefehle" and, once
/// something was written, the entry that deletes it.
List<MapMenuEntry> testLogMenuEntries(BuildContext context, [TestLog? of]) {
  final log = of ?? TestLog.instance;
  void show(String text, {int seconds = 2}) => ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(text),
        duration: Duration(seconds: seconds),
      ),
    );
  return [
    MapMenuEntry(
      icon: Icons.bug_report_outlined,
      tooltip: TestLogTexts.menuTitle,
      note: log.on ? TestLogTexts.onLine : TestLogTexts.offLine,
      semantics: TestLogTexts.switchSemantics(log.on),
      on: log.on,
      keepOpen: true,
      onTap: () {
        final on = !log.on;
        log.setOn(on);
        show(on ? TestLogTexts.onBanner : TestLogTexts.offBanner, seconds: on ? 8 : 2);
      },
    ),
    if (log.hasLog)
      MapMenuEntry(
        icon: Icons.delete_outline,
        tooltip: TestLogTexts.deleteTitle,
        onTap: () async {
          final yes = await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text(TestLogTexts.deleteConfirmTitle),
              content: const Text(TestLogTexts.deleteConfirmBody),
              actions: [
                TextButton(
                  style: TextButton.styleFrom(minimumSize: const Size(96, 56)),
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text(TestLogTexts.deleteConfirmNo),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size(96, 56)),
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text(TestLogTexts.deleteConfirmYes),
                ),
              ],
            ),
          );
          if (yes != true) return;
          await log.clear();
          show(TestLogTexts.deletedBanner);
        },
      ),
  ];
}

/// The small dark "TEST" beside the microphone sign while the test mode
/// writes; it never blinks.
class TestLogPill extends StatelessWidget {
  final TestLog? log;
  const TestLogPill({super.key, this.log});

  @override
  Widget build(BuildContext context) {
    final log = this.log ?? TestLog.instance;
    return ListenableBuilder(
      listenable: log,
      builder: (context, _) => !log.on
          ? const SizedBox.shrink()
          : Semantics(
              label: TestLogTexts.chipSemantics,
              excludeSemantics: true,
              child: Container(
                key: const ValueKey('test-log-pill'),
                height: 24,
                margin: const EdgeInsets.only(right: 8),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: stopButton, borderRadius: BorderRadius.circular(12)),
                child: const Text(
                  TestLogTexts.chip,
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(color: Color(0xFFFFC107), fontSize: 11, fontWeight: FontWeight.w700),
                ),
              ),
            ),
    );
  }
}
