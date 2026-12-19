import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../models.dart';
import 'api_config.dart';

/// Ortssuche und Adressermittlung (Photon, Ersatz: Nominatim).
class GeocodingService {
  final http.Client _client;
  GeocodingService({http.Client? client}) : _client = client ?? http.Client();

  Map<String, String> get _headers => {
        'User-Agent': ApiConfig.userAgent,
        'Accept-Language': 'de',
      };

  Future<List<Place>> search(String query, {LatLng? near}) async {
    final q = query.trim();
    if (q.length < 2) return [];
    try {
      final params = {'q': q, 'limit': '10', 'lang': 'de'};
      if (near != null) {
        params['lat'] = near.latitude.toStringAsFixed(5);
        params['lon'] = near.longitude.toStringAsFixed(5);
      }
      final uri = Uri.parse('${ApiConfig.photonBase}/api/').replace(queryParameters: params);
      final res = await _client.get(uri, headers: _headers).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        return parsePhoton(jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>);
      }
    } catch (_) {
      // weiter mit Nominatim
    }
    return _nominatimSearch(q, near);
  }

  Future<List<Place>> _nominatimSearch(String q, LatLng? near) async {
    final params = {
      'q': q,
      'format': 'jsonv2',
      'limit': '10',
      'addressdetails': '1',
      'accept-language': 'de',
    };
    if (near != null) {
      params['viewbox'] =
          '${near.longitude - 1},${near.latitude + 1},${near.longitude + 1},${near.latitude - 1}';
    }
    final uri = Uri.parse('${ApiConfig.nominatimBase}/search').replace(queryParameters: params);
    final res = await _client.get(uri, headers: _headers).timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) throw Exception('Suche fehlgeschlagen (${res.statusCode})');
    final list = jsonDecode(utf8.decode(res.bodyBytes)) as List;
    return list.map((e) {
      final display = (e['display_name'] as String?) ?? '';
      final parts = display.split(', ');
      final name = (e['name'] as String?)?.isNotEmpty == true ? e['name'] as String : parts.first;
      return Place(
        name: name,
        subtitle: parts.skip(1).take(3).join(', '),
        location: LatLng(double.parse(e['lat'] as String), double.parse(e['lon'] as String)),
      );
    }).toList();
  }

  /// Adresse zu einer Koordinate (z. B. nach langem Drücken auf die Karte).
  Future<Place> reverse(LatLng p) async {
    try {
      final uri = Uri.parse('${ApiConfig.photonBase}/reverse').replace(queryParameters: {
        'lat': p.latitude.toStringAsFixed(6),
        'lon': p.longitude.toStringAsFixed(6),
        'lang': 'de',
      });
      final res = await _client.get(uri, headers: _headers).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final places = parsePhoton(jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>);
        if (places.isNotEmpty) {
          final f = places.first;
          return Place(name: f.name, subtitle: f.subtitle, location: p);
        }
      }
    } catch (_) {}
    return Place(
      name: 'Markierter Ort',
      subtitle: '${p.latitude.toStringAsFixed(5)}, ${p.longitude.toStringAsFixed(5)}',
      location: p,
    );
  }

  /// Wandelt Photon-GeoJSON in Orte um (öffentlich für Tests).
  static List<Place> parsePhoton(Map<String, dynamic> json) {
    final out = <Place>[];
    for (final f in (json['features'] as List? ?? const [])) {
      final props = (f['properties'] as Map).cast<String, dynamic>();
      final coords = f['geometry']['coordinates'] as List;
      final street = props['street'] as String?;
      final hn = props['housenumber'] as String?;
      final streetLine = street == null ? null : (hn == null ? street : '$street $hn');
      final city = (props['city'] ?? props['town'] ?? props['village'] ?? props['district'])
          as String?;
      final cityLine = [props['postcode'], city].whereType<String>().join(' ');

      String name = (props['name'] as String?) ?? streetLine ?? cityLine;
      if (name.isEmpty) name = 'Unbenannter Ort';
      final sub = <String>[
        if (streetLine != null && streetLine != name) streetLine,
        if (cityLine.isNotEmpty && cityLine != name) cityLine,
        if (props['country'] is String && props['country'] != name) props['country'] as String,
      ];
      out.add(Place(
        name: name,
        subtitle: sub.join(', '),
        location: LatLng((coords[1] as num).toDouble(), (coords[0] as num).toDouble()),
      ));
    }
    // Doppelte Treffer entfernen.
    final seen = <String>{};
    return out.where((p) => seen.add('${p.name}|${p.subtitle}')).toList();
  }
}
