import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/echo_guard.dart';

void main() {
  late DateTime now;
  late EchoGuard g;
  setUp(() {
    now = DateTime(2026, 12, 22, 10);
    g = EchoGuard(() => now);
  });

  test('what Navi has just said is Navi, for a while', () {
    g.spoke('Baustelle in 100 Metern'); // 23 characters
    expect(g.isEcho('Baustelle'), isTrue);
    expect(g.isEcho('Baustelle in 100 Metern'), isTrue);
    now = now.add(const Duration(seconds: 3));
    expect(g.isEcho('Baustelle'), isTrue);
    now = now.add(const Duration(seconds: 2));
    expect(g.isEcho('Baustelle'), isFalse);
  });

  test('a command with other words counts during a long turn announcement', () {
    g.spoke('In 300 Metern links abbiegen auf die Hauptstraße und dann der Straße folgen');
    expect(g.isEcho('Tempolimit 50'), isFalse);
    expect(g.isEcho('Stau'), isFalse);
    expect(g.isEcho('links abbiegen'), isTrue);
  });

  test('the own confirmation is no new command, another value right after is', () {
    g.spoke('Tempolimit 50 gespeichert');
    expect(g.isEcho('Tempolimit 50'), isTrue);
    expect(g.isEcho('Tempolimit 60'), isFalse);
    expect(g.isEcho('Tempolimit Ende'), isFalse);
  });

  test('the dead time is short: after a short text the guard is gone within seconds', () {
    g.spoke('Ton an');
    now = now.add(const Duration(seconds: 3));
    expect(g.isEcho('Ton an'), isFalse);
  });

  test('the recogniser writes "200 m" for "200 Metern": still Navi', () {
    g.spoke('Baustelle voraus in 200 Metern');
    expect(g.isEcho('Baustelle voraus in 200 m'), isTrue);
    expect(g.isEcho('Baustelle voraus in 200m'), isTrue);
    expect(g.isEcho('Baustelle voraus in 90 m'), isFalse);
  });

  test('nothing said, nothing is echo; an empty sentence is no echo', () {
    expect(g.isEcho('Stau'), isFalse);
    g.spoke('Stau in 100 Metern');
    expect(g.isEcho(''), isFalse);
  });
}
