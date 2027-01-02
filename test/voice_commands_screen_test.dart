import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/voice_command.dart';
import 'package:navi/screens/voice_commands_screen.dart';
import 'package:navi/texts_commands.dart';
import 'package:navi/widgets/legend_sheet.dart';
import 'package:navi/widgets/voice_commands_entry.dart';

void main() {
  test('every sentence of the page is understood as the page says', () {
    for (final e in CommandTexts.entries) {
      for (final s in [e.say, ...e.alsoSay]) {
        final got = parseVoiceCommand(s);
        // "in advance" gives one example for every kind of sign
        if (e.result is Advance) {
          expect(got is Advance || got is RoadworksAhead, isTrue, reason: '"$s" in "${e.title}"');
        } else if (got is RemoveLimit) {
          // with and without the value
          expect(e.result, const RemoveLimit(), reason: '"$s" in "${e.title}"');
        } else if (got is ExitLimit) {
          // to the right and to the left
          expect(e.result, ExitLimit(got.kmh), reason: '"$s" in "${e.title}"');
        } else {
          expect(got, e.result, reason: '"$s" in "${e.title}"');
        }
      }
      expect(parseVoiceCommand(e.say), e.result, reason: e.title);
    }
  });

  test('every kind of command appears on the page', () {
    final kinds = {for (final e in CommandTexts.entries) e.result.runtimeType};
    expect(kinds, {
      UndoLast,
      Answer,
      SetLimit,
      LiftLimit,
      StartRoadworks,
      EndRoadworks,
      ReportClosure,
      ReportJam,
      TestCall,
      StartTown,
      EndTown,
      SetBack,
      RoadworksAhead,
      Advance,
      RoadworksGone,
      SetGame,
      ReportSigns,
      RemoveSign,
      Lasting,
      ExitLimit,
      RemoveAnySign,
      RemoveLimit,
      RemoveTown,
    });
    expect(CommandTexts.entries.first.result, const UndoLast());
  });

  test('semantics text names title, sentence, alternatives and effect', () {
    final e = CommandTexts.entries.first;
    expect(e.semantics, contains('Du sagst: Zurück.'));
    expect(e.semantics, contains('Auch möglich: Rückgängig, Abbrechen, Löschen.'));
    expect(CommandTexts.entries.firstWhere((e) => e.result is ReportJam).semantics, isNot(contains('Auch möglich')));
  });

  Widget app(Brightness b, {double scale = 1}) => MaterialApp(
    theme: ThemeData(brightness: b),
    builder: (c, w) => MediaQuery(
      data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)),
      child: w!,
    ),
    home: const VoiceCommandsScreen(),
  );

  for (final b in Brightness.values) {
    for (final size in const [Size(360, 760), Size(760, 360)]) {
      testWidgets('page fits and scrolls: $b $size, text 1.3', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(app(b, scale: 1.3));
        expect(find.text('„Zurück“'), findsOneWidget);
        expect(find.text(CommandTexts.intro), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text(CommandTexts.closeButton),
          600,
          maxScrolls: 100,
          scrollable: find.byType(Scrollable).first,
        );
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final on in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets('the answers for the camera stand only where there is one: $on', (tester) async {
      debugDefaultTargetPlatformOverride = on;
      await tester.pumpWidget(app(Brightness.light));
      await tester.pumpAndSettle();
      expect(find.text('„Ja“'), on == TargetPlatform.android ? findsOneWidget : findsNothing);
      debugDefaultTargetPlatformOverride = null;
    });
  }

  testWidgets('each card is one semantics node', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(app(Brightness.light));
    expect(find.bySemanticsLabel(CommandTexts.entries.first.semantics), findsOneWidget);
    handle.dispose();
  });

  testWidgets('the legend button opens the page and back returns', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) =>
              TextButton(onPressed: () => showLegend(c, trafficUnavailable: false), child: const Text('open')),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text(CommandTexts.legendButton),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text(CommandTexts.legendButton));
    await tester.pumpAndSettle();
    expect(find.byType(VoiceCommandsScreen), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text(CommandTexts.closeButton),
      600,
      maxScrolls: 100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text(CommandTexts.closeButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text(CommandTexts.closeButton));
    await tester.pumpAndSettle();
    expect(find.byType(VoiceCommandsScreen), findsNothing);
  });

  testWidgets('the menu entry has title and note and opens the page', (tester) async {
    late MapMenuEntryProbe probe;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) {
            final e = voiceCommandsMenuEntry(c);
            probe = MapMenuEntryProbe(e.tooltip, e.note);
            return TextButton(onPressed: e.onTap, child: const Text('go'));
          },
        ),
      ),
    );
    expect(probe.title, CommandTexts.menuTitle);
    expect(probe.note, CommandTexts.menuSubtitle);
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.byType(VoiceCommandsScreen), findsOneWidget);
  });
}

class MapMenuEntryProbe {
  final String title;
  final String? note;
  MapMenuEntryProbe(this.title, this.note);
}
