@Timeout(Duration(minutes: 5))
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:v2ray_box/v2ray_box.dart';

import '../fake_platform.dart';
import 'cores.dart';
import 'keys.dart' show uuid;

void main() {
  group('facade on the real cores', skip: coresMissing, () {
    late TestSite site;
    late RunningCore server;
    late SpawningPlatform platform;
    late V2rayBox box;
    late String good;
    late String goodTuicLike;

    setUp(() async {
      site = await TestSite.start();
      final ports = [await freePort(), await freePort()];
      server = await RunningCore.start(
        CoreEngine.singbox,
        singboxServer([
          {
            'type': 'vless',
            'listen': '127.0.0.1',
            'listen_port': ports[0],
            'users': [
              {'uuid': uuid},
            ],
          },
          {
            'type': 'snell',
            'version': 5,
            'psk': '0123456789abcdef',
            'listen': '127.0.0.1',
            'listen_port': ports[1],
          },
        ], site),
        waitFor: ports,
      );
      good = 'vless://$uuid@127.0.0.1:${ports[0]}#good';
      // Runs on sing-box only.
      goodTuicLike = 'snell://0123456789abcdef@127.0.0.1:${ports[1]}#snell';
      platform = SpawningPlatform();
      box = V2rayBox.forPlatform(platform);
      await box.initialize(
        options: const ConfigOptions(
          socksPort: 0,
          httpPort: 0,
          connectionTestUrl: 'http://${TestSite.host}/',
        ),
      );
      await box.setServiceMode(VpnMode.proxy);
    });
    tearDown(() async {
      await platform.stop();
      await server.stop();
      await site.stop();
    });

    for (final engine in CoreEngine.values) {
      test('${engine.value}: real delay, mixed batch', () async {
        await box.setCoreEngine(engine);
        final dead = 'vless://$uuid@127.0.0.1:${await freePort()}#dead';
        // The core refuses this key, which must not spoil the others.
        final invalid =
            'vless://$uuid@127.0.0.1:1?security=reality&sni=a.com&pbk=bad#x';
        final links = [good, dead, invalid, goodTuicLike, '$good-2'];
        final arrived = <PingResult>[];
        box.watchPingResults().listen(arrived.add);

        final delays = await box.pingAll(links, timeout: 3000);
        expect(delays[good], greaterThanOrEqualTo(0));
        expect(delays['$good-2'], greaterThanOrEqualTo(0));
        expect(delays[goodTuicLike], greaterThanOrEqualTo(0));
        expect(delays[dead], -1);
        expect(delays[invalid], -1);
        await Future<void>.delayed(Duration.zero);
        expect(arrived.map((r) => r.link), unorderedEquals(links));
        expect(platform.auxRunning, isFalse);
      });
    }

    test('concurrent calls share the one auxiliary slot', () async {
      final results = await Future.wait([
        for (var i = 0; i < 3; i++) box.ping(good),
      ]);
      expect(results, everyElement(greaterThanOrEqualTo(0)));
      expect(platform.auxStarts, 3);
    });

    test('ping works beside a running connection, which pingConnected '
        'measures', () async {
      expect(await box.pingConnected(), -1);
      await box.connect(good);
      expect(await box.pingConnected(), greaterThanOrEqualTo(0));
      expect(await box.ping(goodTuicLike), greaterThanOrEqualTo(0));
      await box.disconnect();
      expect(await box.pingConnected(), -1);
    });

    test('pingConnected passes the local password', () async {
      await box.setConfigOptions(
        box.configOptions.copyWith(
          proxyUsername: 'user',
          proxyPassword: 'p@ss:word',
        ),
      );
      for (final engine in CoreEngine.values) {
        await box.connect(good, engine: engine);
        expect(await box.pingConnected(), greaterThanOrEqualTo(0));
      }
    });

    test('selector group: list, choose, test', () async {
      final dead = 'vless://$uuid@127.0.0.1:${await freePort()}#dead';
      await box.connectProfiles(
        [ProxyProfile.parse(dead), ProxyProfile.parse(good)],
        group: OutboundGroupType.selector,
        engine: CoreEngine.singbox,
      );
      final group = (await box.getOutboundGroups()).single;
      expect(group.tag, 'proxy');
      expect(group.isSelectable, isTrue);
      expect(group.selected, 'proxy-1');
      expect(group.items.map((i) => i.name), ['dead', 'good']);
      expect(await box.pingConnected(timeout: 2000), -1);

      await box.selectOutbound('proxy', 'proxy-2');
      expect((await box.getOutboundGroups()).single.selected, 'proxy-2');
      expect(await box.pingConnected(), greaterThanOrEqualTo(0));
      await expectLater(
        box.selectOutbound('proxy', 'proxy-9'),
        throwsA(isA<V2rayBoxException>()),
      );
    });

    test('urlTestGroup refreshes the delays', () async {
      await box.connectProfiles([
        ProxyProfile.parse(good),
        ProxyProfile.parse(goodTuicLike),
      ], engine: CoreEngine.singbox);
      await box.urlTestGroup('proxy');
      final group = (await box.getOutboundGroups()).single;
      expect(group.type, 'URLTest');
      expect(group.isSelectable, isFalse);
      expect(group.items.map((i) => i.delay), everyElement(greaterThan(0)));
    });

    test('checkConfigJson returns the core\'s own words', () async {
      final config = box.buildConfig([ProxyProfile.parse(good)]);
      expect(await box.checkConfigJson(config), '');
      final broken = jsonDecode(config) as Map<String, dynamic>
        ..['outbounds'] = [
          {'protocol': 'warp-drive'},
        ];
      expect(
        await box.checkConfigJson(jsonEncode(broken)),
        contains('warp-drive'),
      );
    });
  });
}
