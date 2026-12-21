import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/drive_notes.dart';
import 'package:navi/logic/note_send.dart';
import 'package:navi/screens/note_list_page.dart';
import 'package:navi/services/osm_notes_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/texts.dart';
import 'package:navi/widgets/app_theme.dart';
import 'package:navi/widgets/note_row.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _t = DateTime(2026, 12, 21, 14, 5);

final _notes = [
  DriveNote(id: 'a', kind: NoteKind.speed, position: const LatLng(50, 10), time: _t, ownKmh: 80, mapKmh: 100),
  DriveNote(id: 'b', kind: NoteKind.roadworks, position: const LatLng(50.1, 10), time: _t, kmh: 60),
  DriveNote(id: 'c', kind: NoteKind.closure, position: const LatLng(50.2, 10), time: _t),
];

void main() {
  late List<http.Request> requests;
  late Future<http.Response> Function(http.Request) answer;

  NoteSend makeSend([List<DriveNote>? notes]) => NoteSend(notes ?? _notes,
      service: OsmNotesService(
          client: MockClient((r) {
            requests.add(r);
            return answer(r);
          }),
          baseUrl: 'https://osm.test'),
      storage: StorageService());

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    requests = [];
    answer = (_) async => http.Response('<id>99</id>', 200);
  });

  /// The page on top of a start page, like in the app.
  Future<void> open(WidgetTester tester, NoteSend send,
      {Size size = const Size(412, 915), bool dark = false, double scale = 1}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(MaterialApp(
      theme: dark ? darkTheme() : lightTheme(),
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context)
              .push(MaterialPageRoute<void>(builder: (_) => NoteListPage(send: send))),
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  FilledButton mainButton(WidgetTester tester) => tester.widget(find.byType(FilledButton));

  testWidgets('shows title, count, the public notice and unticked rows; send is off', (tester) async {
    await open(tester, makeSend());
    expect(find.text(Texts.osmListTitle), findsOneWidget);
    expect(find.text(Texts.osmCount(3)), findsOneWidget);
    expect(find.textContaining('Eine Meldung ist öffentlich'), findsOneWidget);
    expect(find.byType(NoteRow), findsNWidgets(3));
    expect(tester.widgetList<Checkbox>(find.byType(Checkbox)).every((c) => c.value == false), isTrue);
    expect(mainButton(tester).onPressed, isNull);
    await tester.tap(find.byType(FilledButton), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(requests, isEmpty);
    expect(find.text(Texts.osmSkip), findsOneWidget);
    // Every tap target is at least 48 dp, the buttons 56 dp.
    expect(tester.getSize(find.byType(FilledButton)).height, greaterThanOrEqualTo(56));
    expect(tester.getSize(find.text(Texts.osmSkip)).height, greaterThan(0));
    expect(tester.getSize(find.byType(TextButton).last).height, greaterThanOrEqualTo(56));
    expect(tester.getSize(find.byType(NoteRow).first).height, greaterThanOrEqualTo(64));
  });

  testWidgets('ticking counts the send button, a tap on the card toggles', (tester) async {
    await open(tester, makeSend());
    await tester.tap(find.byType(NoteRow).at(0));
    await tester.tap(find.byType(NoteRow).at(2));
    await tester.pump();
    expect(find.text(Texts.osmSendCount(2)), findsOneWidget);
    await tester.tap(find.byType(NoteRow).at(0));
    await tester.pump();
    expect(find.text(Texts.osmSendCount(1)), findsOneWidget);
    expect(mainButton(tester).onPressed, isNotNull);
  });

  testWidgets('first send asks once; Abbrechen sends nothing and asks again next time', (tester) async {
    await open(tester, makeSend());
    await tester.tap(find.byType(NoteRow).first);
    await tester.pump();
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(find.text(Texts.osmConfirmTitle), findsOneWidget);
    await tester.tap(find.text(Texts.osmConfirmNo));
    await tester.pumpAndSettle();
    expect(requests, isEmpty);
    expect((await SharedPreferences.getInstance()).getBool('osm_note_confirm_seen'), isNull);

    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text(Texts.osmConfirmYes));
    await tester.pumpAndSettle();
    expect(requests, hasLength(1));
    expect(requests.single.bodyFields['text'], contains('80 km/h'));
    expect(requests.single.bodyFields['lat'], '50.0');
    expect(find.text(Texts.osmSuccessCount(1)), findsOneWidget);
    expect(find.text(Texts.osmSuccessLink), findsOneWidget);
    expect(find.text('https://www.openstreetmap.org/note/99'), findsOneWidget);
    expect((await SharedPreferences.getInstance()).getBool('osm_note_confirm_seen'), isTrue);
    await tester.tap(find.text(Texts.osmDone));
    await tester.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('after the first time there is no question', (tester) async {
    SharedPreferences.setMockInitialValues({'osm_note_confirm_seen': true});
    await open(tester, makeSend());
    await tester.tap(find.byType(NoteRow).first);
    await tester.pump();
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(find.text(Texts.osmConfirmTitle), findsNothing);
    expect(requests, hasLength(1));
  });

  testWidgets('while sending the rows and "Nicht senden" are locked', (tester) async {
    SharedPreferences.setMockInitialValues({'osm_note_confirm_seen': true});
    final gate = Completer<http.Response>();
    answer = (_) => gate.future;
    await open(tester, makeSend());
    await tester.tap(find.byType(NoteRow).first);
    await tester.pump();
    await tester.tap(find.byType(FilledButton));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text(Texts.osmSending), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(tester.widget<TextButton>(find.byType(TextButton).last).onPressed, isNull);
    await tester.tap(find.byType(NoteRow).at(1), warnIfMissed: false);
    await tester.pump();
    expect(find.text(Texts.osmSendCount(1)), findsNothing);
    gate.complete(http.Response('<id>1</id>', 200));
    await tester.pumpAndSettle();
    expect(find.text(Texts.osmSuccessCount(1)), findsOneWidget);
  });

  testWidgets('no network: nothing is lost, the list stays, one more try works', (tester) async {
    SharedPreferences.setMockInitialValues({'osm_note_confirm_seen': true});
    answer = (_) async => throw http.ClientException('offline');
    await open(tester, makeSend());
    await tester.tap(find.byType(NoteRow).at(1));
    await tester.pump();
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(find.text(Texts.osmErrorOffline), findsOneWidget);
    expect(find.byType(NoteRow), findsNWidgets(3));
    expect(find.text(Texts.osmNotSent), findsOneWidget);
    expect(find.text(Texts.osmRetryButton), findsOneWidget);
    expect(find.text(Texts.osmCloseButton), findsOneWidget);
    expect(requests, hasLength(1)); // nothing is sent again by itself
    await tester.pump(const Duration(minutes: 5));
    expect(requests, hasLength(1));
    answer = (_) async => http.Response('<id>5</id>', 200);
    await tester.tap(find.text(Texts.osmRetryButton));
    await tester.pumpAndSettle();
    expect(requests, hasLength(2));
    expect(find.text(Texts.osmSuccessCount(1)), findsOneWidget);
  });

  testWidgets('a refusal (403) says so', (tester) async {
    SharedPreferences.setMockInitialValues({'osm_note_confirm_seen': true});
    answer = (_) async => http.Response('', 403);
    await open(tester, makeSend());
    await tester.tap(find.byType(NoteRow).first);
    await tester.pump();
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(find.text(Texts.osmErrorRejected), findsOneWidget);
  });

  testWidgets('partly sent: sent rows go, the others stay marked and ticked', (tester) async {
    SharedPreferences.setMockInitialValues({'osm_note_confirm_seen': true});
    answer = (r) async => r.bodyFields['text']!.contains('road closure')
        ? http.Response('', 500)
        : http.Response('<id>7</id>', 200);
    await open(tester, makeSend());
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byType(NoteRow).at(i));
    }
    await tester.pump();
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(find.text(Texts.osmPartial(2, 3)), findsOneWidget);
    expect(find.byType(NoteRow), findsOneWidget);
    expect(find.text(Texts.osmNotSent), findsOneWidget);
    expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isTrue);
    expect(find.text(Texts.osmRetryButton), findsOneWidget);
  });

  testWidgets('back and "Nicht senden" close the page and send nothing', (tester) async {
    await open(tester, makeSend());
    await tester.tap(find.byType(NoteRow).first);
    await tester.pump();
    await tester.binding.handlePopRoute(); // Android back / iOS swipe
    await tester.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
    expect(requests, isEmpty);
    await open(tester, makeSend()); // a new page, a new list
    await tester.tap(find.text(Texts.osmSkip));
    await tester.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
    expect(requests, isEmpty);
  });

  for (final size in const [Size(412, 915), Size(360, 640), Size(915, 412)]) {
    for (final dark in [false, true]) {
      testWidgets('fits on $size${dark ? ' in the dark' : ''}, also with text at 200 percent', (tester) async {
        for (final scale in [1.0, 2.0]) {
          await open(tester, makeSend(), size: size, dark: dark, scale: scale);
          expect(find.text(Texts.osmListTitle), findsOneWidget);
          expect(find.text(Texts.osmSkip), findsOneWidget);
          // Everything can be reached by scrolling: the last row comes into view.
          await tester.ensureVisible(find.byType(NoteRow).last);
          await tester.pump();
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
        }
      });
    }
  }

  testWidgets('every row reads as one checkbox with its whole text', (tester) async {
    final handle = tester.ensureSemantics();
    await open(tester, makeSend());
    final rows = find.bySemanticsLabel(RegExp('Wird nicht gemeldet'));
    expect(rows, findsNWidgets(3));
    expect(find.bySemanticsLabel(RegExp('Ort auf der Karte · 14:05 Uhr')), findsNWidgets(3));
    final node = tester.getSemantics(rows.first);
    expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    handle.dispose();
  });
}
