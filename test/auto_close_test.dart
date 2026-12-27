import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/auto_close.dart';

void main() {
  test('opens on the first tap and closes on the second', () {
    final menu = AutoClose();
    menu.toggle();
    expect(menu.open, isTrue);
    menu.toggle();
    expect(menu.open, isFalse);
    menu.dispose();
  });

  testWidgets('closes by itself after five minutes, not before', (tester) async {
    final menu = AutoClose()..toggle();
    await tester.pump(const Duration(minutes: 4, seconds: 59));
    expect(menu.open, isTrue);
    await tester.pump(const Duration(seconds: 2));
    expect(menu.open, isFalse);
    menu.dispose();
  });

  testWidgets('the time can be injected', (tester) async {
    final menu = AutoClose(after: const Duration(seconds: 10))..openNow();
    await tester.pump(const Duration(seconds: 11));
    expect(menu.open, isFalse);
    menu.dispose();
  });

  testWidgets('closing by hand cancels the timer; no second notification', (tester) async {
    final menu = AutoClose();
    var calls = 0;
    menu.addListener(() => calls++);
    menu.toggle();
    menu.toggle();
    await tester.pump(const Duration(minutes: 6));
    expect(calls, 2);
    menu.dispose();
  });

  testWidgets('using it again restarts the five minutes', (tester) async {
    final menu = AutoClose()..openNow();
    await tester.pump(const Duration(minutes: 4));
    menu.openNow();
    await tester.pump(const Duration(minutes: 4));
    expect(menu.open, isTrue);
    await tester.pump(const Duration(minutes: 2));
    expect(menu.open, isFalse);
    menu.dispose();
  });

  test('it can be listened to as a ValueListenable<bool>', () {
    final menu = AutoClose();
    final seen = <bool>[];
    menu.addListener(() => seen.add(menu.value));
    menu.openNow();
    menu.close();
    expect(seen, [true, false]);
    menu.dispose();
  });
}
