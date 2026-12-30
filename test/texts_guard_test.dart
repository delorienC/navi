import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Files whose plain words are what the microphone listens for. A sentence
/// (a capital word followed by more) is still not allowed there.
const _recognisedWords = 'logic/voice_command|logic/number_words|logic/game/sign_kind|logic/sentence_collector';

/// Words of the routing protocol and of OpenStreetMap, compared, never shown.
const _protocol = {
  'slight left', 'slight right', 'sharp left', 'sharp right', 'slight §', 'sharp §', //
  'on ramp', 'off ramp', 'new name', 'end of road', 'roundabout turn', 'exit roundabout', 'exit rotary',
  'User-Agent',
};

/// Deliberate exceptions, by file. Each group says why it is no text for the
/// driver.
const _exceptions = <String, Set<String>>{
  // Keys under which the game counts an input, and keys of the trip log.
  'logic/sight_ahead.dart': {'sight § §'},
  'logic/test_log_feed.dart': {'drive end'},
  'logic/trip_review.dart': {'limit end', 'limit §', 'town end', 'works ahead', 'works §'},
  'logic/voice_control.dart': {'limit end', 'town end', 'works §', 'works end'},
  'logic/voice_control_advance.dart': {'exit §', 'ahead §'},
  'logic/voice_control_inputs.dart': {'limit §', 'limit end', 'town end'},
  'logic/voice_control_length.dart': {'limit §'},
  'logic/voice_control_signs.dart': {'works ahead'},
  // What the driver may type or say for a saved place, and how input is folded.
  'logic/saved_places.dart': {'äöüàáâãåèéêëìíîïòóôõùúûñç', r'str\b\.?', 'zuhause daheim home', 'arbeit work'},
  // Patterns that read reports and addresses of other services.
  'services/town_middle.dart': {r'^(\d{5}|(\d{5}, )?Deutschland)$', r'[^a-zäöüß]+'},
  'services/traffic_events.dart': {
    r'(?<![A-Za-z])A\s?(\d{1,3})(?!\d)', r'\bStau\b|Stillstand|stockender Verkehr', //
    r'^(?:-\s*)?Unfall(?![A-Za-zÄÖÜäöüß])', 'beseitigt|geräumt|aufgehoben|beendet|vorbei',
    r'Reisezeitverlust:\s*(\d+)\s*Minute', 'Reisezeitverlust',
    // Errors that only reach the log.
    'Verkehrsdaten sind kein JSON', 'Verkehrsdaten haben ein unbekanntes Format',
  },
  // Requests and headers sent to servers, and their answers.
  'services/api_config.dart': {'Navi/1.0 (+https://github.com/delorienC/navi)'},
  'services/exit_service.dart': {'out tags geom;', 'runtime error'},
  'services/geocoding_service.dart': {'Accept-Language'},
  'services/overpass_service.dart': {'[out:json][timeout:25];(§);out tags geom qt;', 'runtime error'},
  'services/osm_notes_service.dart': {'Socket'},
  'services/road_data/state_download.dart': {'GET', 'Range', 'index §', 'ended early'},
  'services/road_class.dart': {'DE:urban'},
  'services/traffic_service.dart': {'Status §'},
  'services/routing_service.dart': {'Ok', 'NoRoute'},
  // Errors and descriptions that only reach the log.
  'models.dart': {'route too short'},
  'services/geo_math.dart': {'leere Linie'},
  'services/motorbike_bans.dart': {'no motorbike roads'},
  'services/offline/route_cost.dart': {'ScenicRoute finds that one'},
  'services/own_map/land_pack.dart': {'no land pack', 'cut off'},
  'services/own_map/own_map.dart': {'own map'},
  'services/parking.dart': {'no parking'},
  'services/bounded_client.dart': {'answer too large'},
  'services/road_pack.dart': {'no road pack', 'index cut off', 'road file head', 'road file'},
  'services/scenery.dart': {'no scenery'},
  'services/speech_listener.dart': {'mic error'},
  'services/speed_limit.dart': {'§ km/h§', 'no limit'},
  'services/street_parking.dart': {'no street parking'},
  // Places of an error, written into the test log.
  'services/road_pack_file.dart': {'road file copy'},
  'services/phone_search/town_list.dart': {'town list'},
  'services/in_isolate.dart': {'calculation in the background'},
  'services/road_data/road_library.dart': {'road file list'},
  'services/offline_router.dart': {
    'own trails',
    'ways to places without network',
    'route without network',
    'wished routes without network',
    'routes to choose without network', //
  },
  // The name of a font.
  'services/own_map/scene_painter.dart': {'Roboto'},
};

/// The string literals of a Dart file; an interpolation shows as "§", strings
/// inside it count on their own. Comments, imports and exports are skipped.
List<String> _literals(String source) {
  final s = source.replaceAll(RegExp(r'^(import|export|part)\b[^;]*;', multiLine: true), '');
  final found = <String>[];
  late int Function(int, bool) code;
  int string(int i, bool raw) {
    final quote = s.startsWith(s[i] * 3, i) ? s[i] * 3 : s[i];
    final text = StringBuffer();
    i += quote.length;
    while (i < s.length && !s.startsWith(quote, i)) {
      final name = raw || s[i] != r'$' ? null : RegExp(r'\$[A-Za-z_]\w*').matchAsPrefix(s, i);
      if (!raw && s[i] == r'\') {
        text.write(s.substring(i, i + 2));
        i += 2;
      } else if (!raw && s.startsWith(r'${', i)) {
        i = code(i + 2, true);
        text.write('§');
      } else if (name != null) {
        i = name.end;
        text.write('§');
      } else {
        text.write(s[i++]);
      }
    }
    found.add(text.toString());
    return i + quote.length;
  }

  code = (i, inside) {
    var depth = 0;
    while (i < s.length) {
      if (s.startsWith('//', i)) {
        final end = s.indexOf('\n', i);
        i = end < 0 ? s.length : end;
        continue;
      }
      if (s.startsWith('/*', i)) {
        i = s.indexOf('*/', i) + 2;
        continue;
      }
      final raw = s[i] == 'r' && i + 1 < s.length && '\'"'.contains(s[i + 1]) && !RegExp(r'\w').hasMatch(s[i - 1]);
      if (raw) i++;
      if ('\'"'.contains(s[i])) {
        i = string(i, raw);
        continue;
      }
      if (s[i] == '{') depth++;
      if (s[i] == '}') {
        if (inside && depth == 0) return i + 1;
        depth--;
      }
      i++;
    }
    return i;
  };
  code(0, false);
  return found;
}

/// Whether a literal reads like words for a person: it has a space beside
/// letters, starts with a capital or holds an umlaut. One lower case word
/// passes: it cannot be told from a key.
bool _reads(String literal) {
  final t = literal.replaceAll(RegExp(r'\\.'), ' ');
  if (!RegExp('[A-Za-zÄÖÜäöüß]{2}').hasMatch(t)) return false;
  if (RegExp(r'^(https?://|[A-Z]+[_0-9][A-Z0-9_]*$)').hasMatch(t)) return false;
  if (RegExp(r'^[A-Z]\w*\(.*\)$').hasMatch(t)) return false; // toString
  return RegExp(r'[A-Za-zÄÖÜäöüß.,] |  ?[A-Za-zÄÖÜäöü]{2}|^\W*[A-ZÄÖÜ][A-Za-zäöüß]|[äöüÄÖÜß]').hasMatch(t);
}

final _textFile = RegExp(r'^texts\w*\.dart$');

Map<String, String> _sources() => {
  for (final f in Directory('lib').listSync(recursive: true))
    if (f is File && f.path.endsWith('.dart'))
      f.path.replaceAll(r'\', '/').substring('lib/'.length): f.readAsStringSync(),
};

final _packedNumbers = RegExp(r'^services/sign_reader/sign_(net|shape)_weights\.dart$');

void main() {
  test('the scanner finds words, also inside interpolations', () {
    const code = "import 'a b.dart';\n// 'no text'\nf('Ab \${x ? 'Cd ef' : ''} \$y', r'g h');";
    expect(_literals(code), ['Cd ef', '', 'Ab § §', 'g h']);
    expect(['Starten', '§ km', 'voraus jetzt', 'STOP'].every(_reads), isTrue);
    expect(['limit', 'mic-indicator', 'NAVIRD02', 'SetLimit(§)'].any(_reads), isFalse);
  });

  test('no text for the driver stands outside the text files', () {
    final stray = <String>[];
    final used = <String>{};
    _sources().forEach((file, source) {
      if (_textFile.hasMatch(file)) return;
      for (final t in _literals(source).where(_reads)) {
        if (_protocol.contains(t)) continue;
        // The numbers of the nets that read signs, packed: no space, no word.
        if (_packedNumbers.hasMatch(file) && RegExp(r'^[A-Za-z0-9+/=]+$').hasMatch(t)) continue;
        if (RegExp(_recognisedWords).hasMatch(file) && !RegExp('[A-ZÄÖÜ][a-zäöüß]+[ .]').hasMatch(t)) continue;
        if (_exceptions[file]?.contains(t) ?? false) {
          used.add('$file: $t');
        } else {
          stray.add('$file: $t');
        }
      }
    });
    expect(stray, isEmpty, reason: 'Put the text into lib/texts*.dart');
    final listed = {
      for (final e in _exceptions.entries)
        for (final t in e.value) '${e.key}: $t',
    };
    expect(listed.difference(used), isEmpty, reason: 'Exception no longer needed');
  });

  // Older text files repeat short words for different places of the screen;
  // what was gathered from the code stands once.
  test('a sentence gathered from the code stands only once', () {
    const gathered = ['texts_screen.dart', 'texts_guidance.dart', 'texts_errors.dart'];
    final sources = _sources();
    final all = [
      for (final e in sources.entries)
        if (_textFile.hasMatch(e.key)) ..._literals(e.value),
    ];
    final twice = [
      for (final file in gathered)
        for (final t in _literals(sources[file]!).where(_reads))
          if (all.where((x) => x == t).length > 1) '$file: $t',
    ];
    expect(twice, isEmpty);
  });
}
