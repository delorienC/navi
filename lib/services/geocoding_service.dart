import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../texts_errors.dart';
import '../texts_screen.dart';
import 'api_config.dart';
import 'bounded_client.dart';
import 'town_middle.dart';

/// Thrown when Photon cannot give suggestions while typing; the search can
/// still be sent off with Enter (then Nominatim is asked).
class SuggestionsUnavailableException implements Exception {
  /// True when there was no connection at all (not a refusal by the server).
  final bool offline;
  SuggestionsUnavailableException({this.offline = false});

  @override
  String toString() => ErrorTexts.noSuggestions;
}

/// Searches places and finds addresses (Photon, in its place Nominatim).
class GeocodingService {
  final http.Client _client;
  final Future<LatLng?> Function(String name, Area area) _town;
  GeocodingService({http.Client? client, Future<LatLng?> Function(String name, Area area)? town})
    : _client = BoundedClient(client ?? http.Client()),
      _town = town ?? townOnPhone;

  Map<String, String> get _headers => {'User-Agent': ApiConfig.userAgent, 'Accept-Language': 'de'};

  /// Searches for places. Set [submitted] only when the user has sent the search
  /// off: Nominatim forbids suggestions while typing, so it is not asked then.
  Future<List<Place>> search(String query, {LatLng? near, bool submitted = false}) async {
    final q = query.trim();
    if (q.length < 2) return [];
    var offline = false;
    try {
      final params = {'q': q, 'limit': '10', 'lang': 'de'};
      if (near != null) {
        // About 1 km is enough to prefer places nearby.
        params['lat'] = near.latitude.toStringAsFixed(2);
        params['lon'] = near.longitude.toStringAsFixed(2);
      }
      final uri = Uri.parse('${ApiConfig.photonBase}/api/').replace(queryParameters: params);
      final res = await _client.get(uri, headers: _headers).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
        await _toTowns(json);
        return parsePhoton(json);
      }
    } catch (e) {
      offline = isConnectionError(e);
    }
    if (!submitted) throw SuggestionsUnavailableException(offline: offline);
    return _nominatimSearch(q, near);
  }

  /// Moves a municipality to the town it is named after: one of the other hits,
  /// or a place on the maps of the phone. If there is none it stays.
  Future<void> _toTowns(Map<String, dynamic> json) async {
    final all = [for (final f in (json['features'] as List? ?? const [])) (f as Map).cast<String, dynamic>()];
    LatLng at(Map f) {
      final c = f['geometry']['coordinates'] as List;
      return LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble());
    }

    for (final f in all) {
      try {
        final p = f['properties'] as Map, name = p['name'], box = p['extent'];
        if (p['osm_value'] != 'municipality' || name is! String || box is! List) continue;
        final [west, north, east, south] = [for (final v in box) (v as num).toDouble()];
        final area = (south: south, west: west, north: north, east: east);
        LatLng? town;
        for (final o in all) {
          final q = o['properties'] as Map;
          if (q['osm_key'] == 'place' &&
              const {'city', 'town', 'village'}.contains(q['osm_value']) &&
              q['name'] is String &&
              sameTown(name, q['name'] as String) &&
              inArea(at(o), area)) {
            town ??= at(o);
          }
        }
        town ??= await _town(name, area);
        if (town != null) {
          f['geometry'] = {
            'coordinates': [town.longitude, town.latitude],
          };
        }
      } catch (_) {
        // The middle of the municipality then.
      }
    }
  }

  /// No connection (as opposed to a server that answered badly).
  static bool isConnectionError(Object e) => e is SocketException || e is http.ClientException || e is TimeoutException;

  Future<List<Place>> _nominatimSearch(String q, LatLng? near) async {
    final params = {'q': q, 'format': 'jsonv2', 'limit': '10', 'addressdetails': '1', 'accept-language': 'de'};
    if (near != null) {
      final lon = near.longitude, lat = near.latitude;
      params['viewbox'] = [lon - 1, lat + 1, lon + 1, lat - 1].map((v) => v.toStringAsFixed(2)).join(',');
    }
    final uri = Uri.parse('${ApiConfig.nominatimBase}/search').replace(queryParameters: params);
    final res = await _client.get(uri, headers: _headers).timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) throw Exception(ErrorTexts.searchFailed(res.statusCode));
    final list = jsonDecode(utf8.decode(res.bodyBytes)) as List;
    return Future.wait(
      list.map((e) async {
        final display = (e['display_name'] as String?) ?? '';
        final parts = display.split(', ');
        final name = (e['name'] as String?)?.isNotEmpty == true ? e['name'] as String : parts.first;
        return Place(
          name: name,
          subtitle: parts.skip(1).take(3).join(', '),
          location:
              await _nominatimTown(e as Map, name) ??
              LatLng(double.parse(e['lat'] as String), double.parse(e['lon'] as String)),
        );
      }),
    );
  }

  /// As [_toTowns], for a hit of Nominatim.
  Future<LatLng?> _nominatimTown(Map hit, String name) async {
    try {
      if (hit['addresstype'] != 'municipality') return null;
      final [south, north, west, east] = [for (final v in hit['boundingbox'] as List) double.parse('$v')];
      return await _town(name, (south: south, west: west, north: north, east: east));
    } catch (_) {
      // without a better middle the hit stays as it was
      return null;
    }
  }

  /// The address of a position (such as after a long press on the map).
  Future<Place> reverse(LatLng p) async {
    try {
      final uri = Uri.parse('${ApiConfig.photonBase}/reverse').replace(
        queryParameters: {'lat': p.latitude.toStringAsFixed(6), 'lon': p.longitude.toStringAsFixed(6), 'lang': 'de'},
      );
      final res = await _client.get(uri, headers: _headers).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final places = parsePhoton(jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>);
        if (places.isNotEmpty) {
          final f = places.first;
          return Place(name: f.name, subtitle: f.subtitle, location: p);
        }
      }
    } catch (_) {} // no address: the point keeps a plain name
    return Place(
      name: ScreenTexts.markedPlace,
      subtitle: '${p.latitude.toStringAsFixed(5)}, ${p.longitude.toStringAsFixed(5)}',
      location: p,
    );
  }

  /// Reads Photon GeoJSON into places (public for tests).
  static List<Place> parsePhoton(Map<String, dynamic> json) {
    final out = <Place>[];
    for (final f in (json['features'] as List? ?? const [])) {
      final props = (f['properties'] as Map).cast<String, dynamic>();
      final coords = f['geometry']['coordinates'] as List;
      final street = props['street'] as String?;
      final hn = props['housenumber'] as String?;
      final streetLine = street == null ? null : (hn == null ? street : '$street $hn');
      final city = (props['city'] ?? props['town'] ?? props['village'] ?? props['district']) as String?;
      final cityLine = [props['postcode'], city].whereType<String>().join(' ');

      String name = (props['name'] as String?) ?? streetLine ?? cityLine;
      if (name.isEmpty) name = ScreenTexts.unnamedPlace;
      final sub = <String>[
        if (streetLine != null && streetLine != name) streetLine,
        if (cityLine.isNotEmpty && cityLine != name) cityLine,
        if (props['country'] is String && props['country'] != name) props['country'] as String,
      ];
      out.add(
        Place(
          name: name,
          subtitle: sub.join(', '),
          location: LatLng((coords[1] as num).toDouble(), (coords[0] as num).toDouble()),
        ),
      );
    }
    // Drop hits that come twice.
    final seen = <String>{};
    return out.where((p) => seen.add('${p.name}|${p.subtitle}')).toList();
  }
}
