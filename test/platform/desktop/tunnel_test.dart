/// A real tunnel on Linux: traffic of an ordinary program that knows
/// nothing about the proxy has to arrive through the server.
///
/// Changes the network of the machine, so it only runs when asked to:
/// `V2RAY_BOX_TUN_TEST=1`, in a container with NET_ADMIN and /dev/net/tun. As
/// root, or as a user with `sudo` and cores that have `cap_net_admin`.
@Timeout(Duration(minutes: 3))
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:v2ray_box/v2ray_box.dart';

import '../../cores/cores.dart';
import 'host.dart';

const uuid = 'b831381d-6324-4d53-ad4f-8cda48b30811';

final _isRoot = Process.runSync('id', ['-u']).stdout.toString().trim() == '0';

/// [command] with the rights of root, without a prompt.
List<String> asRoot(List<String> command) => [
  if (!_isRoot) ...['sudo', '-n'],
  ...command,
];

void main() {
  final skip = Platform.environment['V2RAY_BOX_TUN_TEST'] != '1'
      ? 'set V2RAY_BOX_TUN_TEST=1 in a container to run it'
      : coresMissing;

  group('tunnel', skip: skip, () {
    late Directory temp;
    late TestSite site;
    late RunningCore server;
    late V2rayBoxDesktop platform;
    late V2rayBox box;
    late String link;
    final alerts = <VpnAlert>[];

    setUp(() async {
      debugDefaultTargetPlatformOverride = hostPlatform;
      temp = await Directory.systemTemp.createTemp('v2ray_box tunnel');
      site = await TestSite.start();
      final port = await freePort();
      server = await RunningCore.start(
        CoreEngine.singbox,
        singboxServer([
          {
            'type': 'vless',
            'listen': '127.0.0.1',
            'listen_port': port,
            'users': [
              {'uuid': uuid},
            ],
          },
        ], site),
        waitFor: [port],
      );
      link = 'vless://$uuid@127.0.0.1:$port#server';
      platform = V2rayBoxDesktop();
      box = V2rayBox.forPlatform(platform);
      await box.initialize(
        desktop: DesktopOptions(
          coreDirectory: File(corePath(CoreEngine.xray)).parent.path,
          dataDirectory: temp.path,
        ),
        options: const ConfigOptions(
          socksPort: 0,
          httpPort: 0,
          logLevel: LogLevel.info,
          // Names get placeholder addresses from the core itself, so this
          // needs no reachable DNS server.
          dns: DnsOptions(fakeDns: true),
          connectionTestUrl: 'http://${TestSite.host}/',
        ),
      );
      await box.setServiceMode(VpnMode.vpn);
      alerts.clear();
      box.watchAlerts().listen(alerts.add);
    });
    tearDown(() async {
      await box.disconnect();
      await server.stop();
      await site.stop();
      debugDefaultTargetPlatformOverride = null;
      await temp.delete(recursive: true);
    });

    /// Fetches without any proxy settings.
    Future<String> fetch(String url) async {
      final result = await Process.run('curl', [
        '--noproxy',
        '*',
        '-sS',
        '--max-time',
        '8',
        url,
      ]);
      return '${result.stdout}${result.stderr}'.trim();
    }

    Future<String> network() async => [
      for (final command in [
        'ip addr',
        'ip route show table all',
        'ip rule',
        'cat /etc/resolv.conf',
      ])
        (await Process.run('sh', ['-c', command])).stdout,
    ].join('\n');

    Future<void> connected() async {
      for (var i = 0; i < 200; i++) {
        final status = await box.getStatus();
        if (status == VpnStatus.started) return;
        if (status == VpnStatus.stopped) break;
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      fail('$alerts\n${(await box.getLogs()).join('\n')}');
    }

    /// Gives the default route a [metric]. NetworkManager uses 100 and more;
    /// a container has 0.
    Future<void> setMetric(int metric) async {
      final route =
          '${(await Process.run('ip', ['route', 'show', 'default'])).stdout}'
              .trim()
              .replaceFirst(RegExp(r' metric \d+'), '')
              .split(' ');
      await Process.run('sudo', ['-n', 'ip', 'route', 'del', 'default']);
      final result = await Process.run('sudo', [
        '-n',
        'ip',
        'route',
        'add',
        ...route,
        'metric',
        '$metric',
      ]);
      expect(result.exitCode, 0, reason: '${result.stderr}');
    }

    setUp(() => setMetric(100));

    // The generated configuration routes 0.0.0.0/0, for which Xray adds a
    // route with metric 1. That loses against a default route with metric 0,
    // and then nothing enters the tunnel. Two halves always win.
    test('xray, default route without a metric, split routes', () async {
      await setMetric(0);
      final config =
          jsonDecode(
                box.buildConfig(
                  [ProxyProfile.parse(link)],
                  engine: CoreEngine.xray,
                  options: box.configOptions.copyWith(
                    socksPort: await freePort(),
                    httpPort: await freePort(),
                  ),
                ),
              )
              as Map<String, dynamic>;
      final tun = (config['inbounds'] as List).firstWhere(
        (inbound) => (inbound as Map)['tag'] == 'tun-in',
      );
      (tun as Map)['settings']['autoSystemRoutingTable'] = [
        '0.0.0.0/1',
        '128.0.0.0/1',
      ];
      await box.connectWithJson(jsonEncode(config), engine: CoreEngine.xray);
      await connected();
      expect(await fetch('http://198.51.100.7/'), TestSite.body);
      expect(await fetch('http://${TestSite.host}/'), TestSite.body);
    });

    for (final engine in CoreEngine.values) {
      for (final elevated in [false, true]) {
        test('${engine.value}, ${elevated ? 'elevated' : 'direct'}', () async {
          // The real script; only the password prompt is left out.
          if (elevated) platform.elevator = (s) => asRoot(['/bin/sh', '-c', s]);
          await box.setCoreEngine(engine);
          final before = await network();
          // A documentation address that nobody answers.
          expect(await fetch('http://198.51.100.7/'), isNot(TestSite.body));

          await box.connect(link);
          await connected();
          expect(
            await fetch('http://198.51.100.7/'),
            TestSite.body,
            reason: (await box.getLogs()).join('\n'),
          );
          expect(
            await fetch('http://${TestSite.host}/'),
            TestSite.body,
            reason: (await box.getLogs()).join('\n'),
          );
          final stats = await box
              .watchStats()
              .firstWhere((s) => s.downlinkTotal > 0)
              .timeout(const Duration(seconds: 5));
          expect(stats.downlinkTotal, greaterThan(0));
          expect(await box.pingConnected(), greaterThanOrEqualTo(0));
          expect(await box.ping(link), greaterThanOrEqualTo(0));
          expect(await box.getLogs(), isNotEmpty);
          expect(
            File('${temp.path}/run/$pid/config.json').existsSync(),
            isFalse,
          );

          await box.disconnect();
          expect(alerts, isEmpty);
          expect(await network(), before);

          // A core of this user can use what the elevated one left.
          await box.setServiceMode(VpnMode.proxy);
          await box.setConfigOptions(
            box.configOptions.copyWith(systemProxy: false),
          );
          await box.connect(link);
          await connected();
          expect(alerts, isEmpty);
        });
      }
    }

    test('a refused password prompt is reported', () async {
      platform.elevator = (_) => ['sh', '-c', 'echo dismissed >&2; exit 126'];
      await box.connect(link);
      while (alerts.isEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      expect(alerts.single.type, VpnAlertType.elevationDenied);
      expect(alerts.single.message, 'dismissed');
      expect(await box.getStatus(), VpnStatus.stopped);
    });
  });
}
