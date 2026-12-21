import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/drive_notes.dart';
import 'package:navi/logic/note_prompt.dart';

void main() {
  var now = DateTime(2026, 12, 21, 14);
  var changes = 0;
  late NotePrompt prompt;
  final one = [DriveNote(id: 'a', kind: NoteKind.closure, position: const LatLng(50, 10), time: DateTime(2026))];

  setUp(() {
    now = DateTime(2026, 12, 21, 14);
    changes = 0;
    prompt = NotePrompt(() => now, () => changes++,
        standFor: const Duration(seconds: 5), holdFor: const Duration(minutes: 10));
  });
  tearDown(() => prompt.dispose());

  test('an empty list shows nothing at all', () {
    prompt.hold(const [], kmh: 0);
    expect(prompt.ready, isFalse);
    expect(prompt.take(), isNull);
    expect(changes, 0);
  });

  test('standing at the end: the list is ready at once, and handed over only once', () {
    prompt.hold(one, kmh: 3);
    expect(prompt.ready, isTrue);
    expect(prompt.take(), hasLength(1));
    expect(prompt.take(), isNull);
  });

  test('ending while driving holds the list until the car has stood for five seconds', () {
    prompt.hold(one, kmh: 40);
    expect(prompt.ready, isFalse);
    prompt.onSpeed(30);
    prompt.onSpeed(2);
    now = now.add(const Duration(seconds: 4));
    expect(prompt.ready, isFalse);
    prompt.onSpeed(1);
    now = now.add(const Duration(seconds: 2));
    expect(prompt.ready, isTrue);
  });

  test('moving again restarts the standing time', () {
    prompt.hold(one, kmh: 40);
    prompt.onSpeed(0);
    now = now.add(const Duration(seconds: 4));
    prompt.onSpeed(20);
    prompt.onSpeed(0);
    now = now.add(const Duration(seconds: 4));
    expect(prompt.ready, isFalse);
  });

  test('after ten minutes without standing the list is dropped', () {
    prompt.hold(one, kmh: 40);
    now = now.add(const Duration(minutes: 11));
    prompt.onSpeed(0);
    now = now.add(const Duration(seconds: 6));
    expect(prompt.ready, isFalse);
    expect(prompt.take(), isNull);
  });

  test('a timer tells when standing is long enough, though no further fix comes', () async {
    final quick = NotePrompt(DateTime.now, () => changes++,
        standFor: const Duration(milliseconds: 50), holdFor: const Duration(minutes: 1));
    addTearDown(quick.dispose);
    quick.hold(one, kmh: 40);
    final before = changes;
    quick.onSpeed(0);
    await Future<void>.delayed(const Duration(milliseconds: 150));
    expect(changes, greaterThan(before));
    expect(quick.ready, isTrue);
  });

  test('a new drive discards the list', () {
    prompt.hold(one, kmh: 0);
    prompt.discard();
    expect(prompt.ready, isFalse);
  });
}
