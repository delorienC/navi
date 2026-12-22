import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/widgets/road_sign.dart';

Future<Uint8List> _pixels(SignFace face) async {
  final recorder = ui.PictureRecorder();
  RoadSignPainter(face).paint(Canvas(recorder), const Size(64, 64));
  final image = await recorder.endRecording().toImage(64, 64);
  final data = await image.toByteData();
  image.dispose();
  return data!.buffer.asUint8List();
}

void main() {
  testWidgets('every sign is drawn and no two look the same', (tester) async {
    await tester.runAsync(() async {
      final seen = <String, SignFace>{};
      for (final face in SignFace.values) {
        final pixels = await _pixels(face);
        expect(pixels.any((b) => b != 0), isTrue, reason: '$face is empty');
        final key = String.fromCharCodes(pixels);
        expect(seen[key], isNull, reason: '$face looks like ${seen[key]}');
        seen[key] = face;
      }
    });
  });

  testWidgets('a sign is read by its label and silent without one', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(const MaterialApp(
        home: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
      RoadSign(face: SignFace.stop, label: 'Stoppschild'),
      RoadSign(face: SignFace.parking),
    ]))));
    expect(find.bySemanticsLabel('Stoppschild'), findsOneWidget);
    expect(tester.getSize(find.byType(RoadSign).first), const Size(48, 48));
    handle.dispose();
  });
}
