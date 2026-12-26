import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:v2ray_box/v2ray_box.dart';

import '../fake_platform.dart';

void main() {
  test('update replaces files only with valid data', () async {
    final data = await Directory.systemTemp.createTemp('v2ray_box_geo');
    addTearDown(() => data.delete(recursive: true));
    var body = <int>[0x0a, 0];
    final server = await serve((r) => r.response.add(body));
    addTearDown(() => server.close(force: true));
    final platform = FakePlatform(dataDirectory: '${data.path}/new');
    final geo = V2rayBox.forPlatform(platform).geoAssets;

    expect(await geo.getSources(), GeoAssets.defaultSources);
    expect(await geo.isInstalled(), isFalse);
    final base = 'http://127.0.0.1:${server.port}';
    await geo.setSources({'geoip.dat': '$base/i', 'geosite.dat': '$base/s'});
    await geo.update();
    expect(await geo.isInstalled(), isTrue);
    expect((await geo.status()).first.size, 2);

    body = '<html>blocked</html>'.codeUnits;
    await expectLater(geo.update(), throwsA(isA<V2rayBoxException>()));
    expect((await geo.status()).first.size, 2);

    await geo.setSources(null);
    expect(await geo.getSources(), GeoAssets.defaultSources);
    expect(geo.setSources({'x': base}), throwsArgumentError);
  });
}
