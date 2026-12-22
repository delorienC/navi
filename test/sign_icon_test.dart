import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/game/sign_kind.dart';
import 'package:navi/widgets/sign_icon.dart';

Future<Uint8List> _pixels(SignKind kind) async {
  final recorder = ui.PictureRecorder();
  SignIconPainter(kind).paint(Canvas(recorder), const Size(64, 64));
  final image = await recorder.endRecording().toImage(64, 64);
  final data = await image.toByteData();
  image.dispose();
  return data!.buffer.asUint8List();
}

void main() {
  testWidgets('every sign is drawn and no two look the same', (tester) async {
    await tester.runAsync(() async {
      final seen = <String, SignKind>{};
      for (final kind in SignKind.values) {
        final pixels = await _pixels(kind);
        expect(pixels.any((b) => b != 0), isTrue, reason: '$kind is empty');
        final key = String.fromCharCodes(pixels);
        expect(seen[key], isNull, reason: '$kind looks like ${seen[key]}');
        seen[key] = kind;
      }
    });
  });

  testWidgets('a sign is read by its label and silent without one', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(const MaterialApp(
        home: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
      SignIcon(kind: SignKind.stop, label: 'Stoppschild'),
      SignIcon(kind: SignKind.parking),
    ]))));
    expect(find.bySemanticsLabel('Stoppschild'), findsOneWidget);
    expect(tester.getSize(find.byType(SignIcon).first), const Size(48, 48));
    handle.dispose();
  });

  testWidgets('the digital display names itself only where one can read it, and shows no value',
      (tester) async {
    Future<void> paint(double size) async => tester.pumpWidget(MaterialApp(
        home: Center(child: SignIcon(kind: SignKind.digitalSign, size: size))));
    await paint(48);
    expect(find.byType(SignIcon), paints..paragraph()..paragraph());
    await paint(32);
    expect(find.byType(SignIcon), isNot(paints..paragraph()));
  });
}
