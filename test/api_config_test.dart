import 'package:flutter_test/flutter_test.dart';
import 'package:navi/services/api_config.dart';

void main() {
  test('a release loads road data over https only', () {
    String release(String base) => ApiConfig.safeBase(base, release: true);
    expect(release('https://example.org/roads'), 'https://example.org/roads');
    expect(release('http://192.168.0.2:8000'), isEmpty);
    expect(release('HTTP://example.org'), isEmpty);
    expect(release(''), isEmpty);
    expect(ApiConfig.safeBase('http://192.168.0.2:8000', release: false), 'http://192.168.0.2:8000');
  });
}
