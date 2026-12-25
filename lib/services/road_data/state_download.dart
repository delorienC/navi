import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import '../road_pack.dart';

/// One state file as the server offers it (index.json).
typedef RemoteState = ({String id, String file, int size, String sha256, String date});

/// The file did not match its checksum or is no road file.
class CorruptDownload implements Exception {}

/// The driver stopped the download; what arrived is kept.
class CancelledDownload implements Exception {}

/// No answer for this long: the connection is gone.
const _stall = Duration(seconds: 12);

final _fileName = RegExp(r'^[a-z-]+\.roads$');
final _checksum = RegExp(r'^[0-9a-f]{64}$');

/// Fetches the list of the files at [base]. Entries that are odd are left out,
/// so nothing from the server ever names a path on the phone.
Future<Map<String, RemoteState>> fetchIndex(http.Client client, String base, String userAgent) async {
  final res = await client.get(Uri.parse('$base/index.json'), headers: {'User-Agent': userAgent}).timeout(_stall);
  if (res.statusCode != 200) throw HttpException('index ${res.statusCode}');
  final out = <String, RemoteState>{};
  for (final s in (jsonDecode(utf8.decode(res.bodyBytes)) as Map)['states'] as List) {
    final id = s['id'] as String, file = s['file'] as String, sum = s['sha256'] as String;
    if (file != '$id.roads' || !_fileName.hasMatch(file) || !_checksum.hasMatch(sum)) continue;
    out[id] = (id: id, file: file, size: (s['size'] as num).toInt(), sha256: sum, date: s['date'] as String);
  }
  return out;
}

/// Loads [state] into `folder/<id>.roads`. A broken off download goes on
/// where it stopped. An older file of the state stays until the new one is
/// complete and checked.
Future<void> downloadState(http.Client client, Uri url, RemoteState state, Directory folder, String userAgent,
    {void Function(int bytes)? onProgress, bool Function()? cancelled}) async {
  // The checksum in the name: a newer file never continues an older one.
  final part = File('${folder.path}/${state.id}.${state.sha256.substring(0, 12)}.part');
  await for (final old in folder.list()) {
    final name = old.uri.pathSegments.last;
    if (old is File && old.path != part.path && name.startsWith('${state.id}.') && name.endsWith('.part')) {
      await old.delete();
    }
  }
  var have = await part.exists() ? await part.length() : 0;
  if (have > state.size) have = 0;
  if (have < state.size) {
    final request = http.Request('GET', url)..headers['User-Agent'] = userAgent;
    if (have > 0) request.headers['Range'] = 'bytes=$have-';
    final res = await client.send(request).timeout(_stall);
    if (res.statusCode != 200 && res.statusCode != 206) throw HttpException('${res.statusCode}');
    if (res.statusCode == 200) have = 0; // the server starts over
    final out = part.openSync(mode: have > 0 ? FileMode.append : FileMode.write);
    try {
      await for (final chunk in res.stream.timeout(_stall)) {
        if (cancelled?.call() ?? false) throw CancelledDownload();
        out.writeFromSync(chunk);
        have += chunk.length;
        if (have > state.size) break;
        onProgress?.call(have);
      }
    } finally {
      out.closeSync();
    }
    if (have < state.size) throw const HttpException('ended early');
  }
  if (!await _checked(part.path, state.sha256)) {
    await part.delete();
    throw CorruptDownload();
  }
  await part.rename('${folder.path}/${state.id}.roads');
}

// In its own isolate: hundreds of megabytes must not stop the screen.
Future<bool> _checked(String path, String sum) => Isolate.run(() async {
      final digest = await sha256.bind(File(path).openRead()).first;
      if (digest.toString() != sum) return false;
      final pack = RoadPack.open(path);
      pack?.close();
      return pack != null;
    });
