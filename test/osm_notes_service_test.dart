import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:navi/services/api_config.dart';
import 'package:navi/services/osm_notes_service.dart';

void main() {
  late List<http.Request> sent;

  OsmNotesService service(Future<http.Response> Function(http.Request) answer) => OsmNotesService(
      client: MockClient((r) {
        sent.add(r);
        return answer(r);
      }),
      baseUrl: 'https://osm.test',
      timeout: const Duration(milliseconds: 100));

  setUp(() => sent = []);

  test('sends lat, lon and text form-encoded, without a login, with the app\'s User-Agent', () async {
    final res = await service((_) async => http.Response('<osm><note><id>4711</id></note></osm>', 200))
        .send(50.5, 10.25, 'Hallo\nHello');
    expect(res.ok, isTrue);
    expect(res.id, 4711);
    final r = sent.single;
    expect((r.method, r.url.toString()), ('POST', 'https://osm.test/api/0.6/notes'));
    expect(r.bodyFields, {'lat': '50.5', 'lon': '10.25', 'text': 'Hallo\nHello'});
    expect(r.headers['User-Agent'], ApiConfig.userAgent);
    expect(r.headers.containsKey('Authorization'), isFalse);
  });

  test('the real server is the default address', () {
    expect(OsmNotesService().baseUrl, 'https://api.openstreetmap.org');
  });

  test('success without a readable number is still success', () async {
    final res = await service((_) async => http.Response('ok', 200)).send(1, 2, 't');
    expect((res.ok, res.id), (true, null));
  });

  test('no connection and no answer in time are "offline"', () async {
    final a = await service((_) async => throw http.ClientException('no route')).send(1, 2, 't');
    expect(a.failure, NoteFailure.offline);
    final b = await service((_) => Completer<http.Response>().future).send(1, 2, 't');
    expect(b.failure, NoteFailure.offline);
  });

  test('4xx (also 401 and 403 for anonymous notes) is "rejected"', () async {
    for (final code in [400, 401, 403, 429]) {
      final res = await service((_) async => http.Response('', code)).send(1, 2, 't');
      expect((code, res.failure), (code, NoteFailure.rejected));
    }
  });

  test('5xx and strange errors are "failed"', () async {
    expect((await service((_) async => http.Response('', 503)).send(1, 2, 't')).failure, NoteFailure.failed);
    expect((await service((_) async => throw StateError('x')).send(1, 2, 't')).failure, NoteFailure.failed);
  });

  test('reads the number from XML and JSON answers', () {
    expect(OsmNotesService.parseNoteId('<id>12</id>'), 12);
    expect(OsmNotesService.parseNoteId('{"properties": {"id": 34}}'), 34);
    expect(OsmNotesService.parseNoteId('nothing'), isNull);
  });
}
