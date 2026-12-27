import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/ahead_tracker.dart';
import 'package:navi/widgets/ahead_sign.dart';
import 'package:navi/widgets/navigation_overlay.dart';
import 'package:navi/widgets/palette.dart';
import 'package:navi/widgets/strip_capsule.dart';

/// The test font is a block font (every letter as wide as it is high), so the
/// real Roboto of the Flutter SDK is loaded: only then the widths mean something.
Future<void> loadRoboto() async {
  final root = Platform.environment['FLUTTER_ROOT'];
  final dir = root == null ? null : '$root/bin/cache/artifacts/material_fonts';
  final loader = FontLoader('Roboto');
  for (final f in ['Roboto-Regular.ttf', 'Roboto-Medium.ttf', 'Roboto-Bold.ttf']) {
    final file = File('$dir/$f');
    if (dir != null && file.existsSync()) {
      loader.addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
    }
  }
  await loader.load();
}

void main() {
  setUpAll(loadRoboto);
  const hint = AheadSpot('a', AheadKind.limit, 200, kmh: 50);
  final h = AheadHint(hint, 60);

  test('the capsule text: with the word, and at large text without it', () {
    expect(h.capsuleText(), 'Höchstens 50 · 60 m');
    expect(h.capsuleText(large: true), '50 · 60 m');
    expect(AheadHint(const AheadSpot('e', AheadKind.limitEnds, 1), 60).capsuleText(large: true), '60 m');
  });

  // The capsule in landscape sits in a column of 60 percent of what the
  // banner leaves, minus the menu button: this is its real width.
  Future<RenderParagraph> pump(WidgetTester tester, double scale) async {
    tester.view.physicalSize = const Size(760, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final maxWidth = (760 - bannerColumnWidth(760)) * 0.6 - 56 - 8;
    await tester.pumpWidget(
      MaterialApp(
        builder: (c, w) => MediaQuery(
          data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)),
          child: w!,
        ),
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: StripCapsule(
                icon: AheadSign(hint: h, size: 24),
                text: h.capsuleText(large: scale > 1.15),
                semantics: h.shown,
                fill: calmAmber,
                color: ink,
              ),
            ),
          ),
        ),
      ),
    );
    return tester.renderObject<RenderParagraph>(find.byType(RichText).last);
  }

  testWidgets('text 1.0: the whole line with the word fits', (tester) async {
    final p = await pump(tester, 1.0);
    expect(p.text.toPlainText(), 'Höchstens 50 · 60 m');
    expect(p.didExceedMaxLines, isFalse);
  });

  testWidgets('text 1.3: number and distance are whole, not cut', (tester) async {
    final p = await pump(tester, 1.3);
    expect(p.text.toPlainText(), '50 · 60 m');
    expect(p.didExceedMaxLines, isFalse);
  });

  testWidgets('with the long text at 1.3 the same width does cut it (why the word goes)', (tester) async {
    final maxWidth = (760 - bannerColumnWidth(760)) * 0.6 - 56 - 8;
    tester.view.physicalSize = const Size(760, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (c, w) => MediaQuery(
          data: MediaQuery.of(c).copyWith(textScaler: const TextScaler.linear(1.3)),
          child: w!,
        ),
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: StripCapsule(
                icon: AheadSign(hint: h, size: 24),
                text: h.capsuleText(),
                semantics: h.shown,
                fill: calmAmber,
                color: ink,
              ),
            ),
          ),
        ),
      ),
    );
    final p = tester.renderObject<RenderParagraph>(find.byType(RichText).last);
    expect(p.didExceedMaxLines, isTrue);
  });
}
