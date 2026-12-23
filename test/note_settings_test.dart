import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/note_center.dart';
import 'package:navi/logic/note_settings.dart';
import 'package:navi/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() => NoteCenter.enabled = true);
  tearDownAll(() => NoteCenter.enabled = false);
  test('by default Navi asks and does not send', () {
    const s = NoteSettings();
    expect((s.ask, s.send), (true, false));
    expect(NoteSettings.decode(null), s);
    expect(NoteSettings.decode('kaputt'), s);
  });

  test('the settings survive saving', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService();
    expect(await storage.noteSettings(), const NoteSettings());
    await storage.setNoteSettings(const NoteSettings(ask: false, send: true));
    expect(await storage.noteSettings(), const NoteSettings(ask: false, send: true));
  });
}
