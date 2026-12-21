import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/services/geocoding_service.dart';

void main() {
  late List<Uri> asked;
  GeocodingService serviceWithPhotonDown() => GeocodingService(client: MockClient((request) async {
        asked.add(request.url);
        if (request.url.host.contains('photon')) return http.Response('', 503);
        return http.Response('[{"name":"Brandenburger Tor","display_name":"Brandenburger Tor, Berlin","lat":"52.5163","lon":"13.3777"}]', 200);
      }));
  setUp(() => asked = []);

  test('suggestions while typing never go to Nominatim', () async {
    await expectLater(serviceWithPhotonDown().search('Brandenburger Tor'), throwsException);
    expect(asked.map((u) => u.host), ['photon.komoot.io']);
  });

  test('a submitted search falls back to Nominatim', () async {
    final places = await serviceWithPhotonDown().search('Brandenburger Tor', submitted: true);
    expect(places.single.name, 'Brandenburger Tor');
    expect(asked.last.host, 'nominatim.openstreetmap.org');
  });

  test('the search only learns the rough location', () async {
    await serviceWithPhotonDown()
        .search('Brandenburger Tor', near: const LatLng(52.51631, 13.37777), submitted: true);
    expect(asked.first.queryParameters, containsPair('lat', '52.52'));
    expect(asked.first.queryParameters, containsPair('lon', '13.38'));
    expect(asked.last.queryParameters['viewbox'], '12.38,53.52,14.38,51.52');
  });
}
