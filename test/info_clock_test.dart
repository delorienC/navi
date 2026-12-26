import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/info_clock.dart';

void main() {
  testWidgets('a hint goes 8 s after it was seen, not after it was wanted', (tester) async {
    final c = InfoClock();
    var told = 0;
    c.addListener(() => told++);
    expect(c.wants('a', holds: true), isTrue);
    await tester.pump(const Duration(seconds: 20)); // waited behind a warning
    expect(c.wants('a', holds: true), isTrue);
    c.seen('a');
    await tester.pump(const Duration(seconds: 7));
    c.seen('a'); // drawn again: the time does not start anew
    expect(c.wants('a', holds: true), isTrue);
    await tester.pump(const Duration(seconds: 1));
    expect((c.wants('a', holds: true), told), (false, 1));
    c.reset(); // the next drive
    expect(c.wants('a', holds: true), isTrue);
    c.dispose();
  });

  testWidgets('it comes back only if its reason went, and after 5 minutes', (tester) async {
    var now = DateTime(2026, 1, 1, 12);
    final c = InfoClock(() => now);
    c.wants('a', holds: true, again: true);
    c.seen('a');
    await tester.pump(InfoClock.shown);
    now = now.add(const Duration(minutes: 9));
    expect(c.wants('a', holds: true, again: true), isFalse, reason: 'the reason never went');
    c.wants('a', holds: false, again: true);
    expect(c.wants('a', holds: true), isFalse, reason: 'once per drive');
    expect(c.wants('a', holds: true, again: true), isTrue);
    c.seen('a');
    await tester.pump(InfoClock.shown);
    c.wants('a', holds: false, again: true);
    now = now.add(const Duration(minutes: 4));
    expect(c.wants('a', holds: true, again: true), isFalse);
    c.dispose();
  });
}
