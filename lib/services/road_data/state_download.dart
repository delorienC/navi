import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import '../bounded_client.dart';
import '../error_trace.dart';
import '../own_map/land_pack.dart';
import '../road_pack.dart';

/// One file as the server offers it.
typedef RemoteFile = ({String name, int size, String sha256});

/// One state as the server offers it (index.json): its roads and, for the map
/// drawn on the phone, its land.
typedef RemoteState = ({String id, String date, RemoteFile roads, RemoteFile? land});

/// The file did not match its checksum or is not one of ours.
class CorruptDownload implements Exception {}

/// The driver stopped the download; what arrived is kept.
class CancelledDownload implements Exception {}

/// No answer for this long: the connection is gone.
const _stall = Duration(seconds: 12);

final _id = RegExp(r'^[a-z-]+$');
final _checksum = RegExp(r'^[0-9a-f]{64}$');

/// Fetches the list of the files at [base]. Entries that are odd are left out,
/// so nothing from the server ever names a path on the phone.
Future<Map<String, RemoteState>> fetchIndex(http.Client client, String base, String userAgent) async {
  final res = await BoundedClient(client)
      .get(Uri.parse('$base/index.json'), headers: {'User-Agent': userAgent})
      .timeout(_stall);
  if (res.statusCode != 200) throw HttpException('index ${res.statusCode}');
  final out = <String, RemoteState>{};
  for (final s in (jsonDecode(utf8.decode(res.bodyBytes)) as Map)['states'] as List) {
    final id = s['id'] as String, roads = _file(s, '$id.roads'), land = s['land'];
    if (!_id.hasMatch(id) || roads == null) continue;
    out[id] = (id: id, date: s['date'] as String, roads: roads, land: land is Map ? _file(land, '$id.land') : null);
  }
  return out;
}

RemoteFile? _file(Map entry, String name) {
  final sum = entry['sha256'] as String;
  if (entry['file'] != name || !_checksum.hasMatch(sum)) return null;
  return (name: name, size: (entry['size'] as num).toInt(), sha256: sum);
}

/// Loads [file] into [folder]. A broken off download goes on where it stopped.
/// Unfinished others of the state are dropped: one file is loaded at a time.
/// An older file of that name stays until the new one is complete and checked.
Future<void> downloadFile(http.Client client, Uri url, RemoteFile file, Directory folder, String userAgent,
    {void Function(int bytes)? onProgress, bool Function()? cancelled}) async {
  // The checksum in the name: a newer file never continues an older one.
  final id = file.name.split('.').first;
  final part = File('${folder.path}/$id.${file.sha256.substring(0, 12)}.part');
  await for (final old in folder.list()) {
    final name = old.uri.pathSegments.last;
    if (old is File && old.path != part.path && name.startsWith('$id.') && name.endsWith('.part')) {
      await old.delete();
    }
  }
  var have = await part.exists() ? await part.length() : 0;
  if (have > file.size) have = 0;
  if (have < file.size) {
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
        if (have > file.size) break;
        onProgress?.call(have);
      }
    } finally {
      out.closeSync();
    }
    if (have < file.size) throw const HttpException('ended early');
  }
  if (!await _checked(part.path, file)) {
    await part.delete();
    throw CorruptDownload();
  }
  await part.rename('${folder.path}/${file.name}');
}

// In its own isolate: hundreds of megabytes must not stop the screen.
Future<bool> _checked(String path, RemoteFile file) => ErrorTrace.isolate(() async {
      final digest = await sha256.bind(File(path).openRead()).first;
      if (digest.toString() != file.sha256) return false;
      if (file.name.endsWith('.land')) {
        final land = LandPack.open(path);
        land?.close();
        return land != null;
      }
      final pack = RoadPack.open(path);
      pack?.close();
      return pack != null && pack.sound;
    });
