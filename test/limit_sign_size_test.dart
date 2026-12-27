import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/widgets/speed_widgets.dart';

/// Height of a digit of the phone's font as part of the font size.
const _digit = 0.711;

/// The font of the phone: the square test font is twice as wide.
Future<void> _loadRoboto() async {
  final dir = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
  final loader = FontLoader('Roboto');
  for (final file in ['Roboto-Regular.ttf', 'Roboto-Bold.ttf', 'Roboto-Black.ttf']) {
    loader.addFont(Future.value(ByteData.view(File('$dir/$file').readAsBytesSync().buffer)));
  }
  await loader.load();
}

void main() {
  setUpAll(_loadRoboto);
  for (final size in [48.0, 56.0, 64.0]) {
    for (final kmh in [5, 80, 120]) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('$kmh on a sign of $size dp, text $scale: the digits are as on the road sign', (tester) async {
          await tester.pumpWidget(
            MaterialApp(
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: Center(
                child: SpeedLimitSign(kmh: kmh, size: size),
              ),
            ),
          );
          final sign = find.byType(SpeedLimitSign);
          expect(tester.getSize(sign), Size.square(size), reason: 'large text bursts nothing');
          final line = tester.renderObject<RenderParagraph>(find.text('$kmh'));
          final style = line.text.style!;
          final height = line.textScaler.scale(style.fontSize!) * _digit / size;
          // Three digits may be lower, so they fit.
          expect(height, lessThanOrEqualTo(0.45));
          expect(height, greaterThanOrEqualTo(kmh < 100 ? 0.42 : 0.25));
          // Inside the white of the sign, with a little air.
          final box = tester.getRect(sign);
          final left = line.localToGlobal(Offset.zero).dx;
          final right = line.localToGlobal(Offset(line.size.width, 0)).dx;
          expect(left, greaterThanOrEqualTo(box.left + size * 0.14));
          expect(right, lessThanOrEqualTo(box.right - size * 0.14));
          expect((left + right) / 2, closeTo(box.center.dx, 0.5));
        });
      }
    }
  }
}
