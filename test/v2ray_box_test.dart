import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:v2ray_box/v2ray_box.dart';

import 'fake_platform.dart';

const _id = 'b831381d-6324-4d53-ad4f-8cda48b30811';
const _vless = 'vless://$_id@example.com:443?security=tls#first';
const _tuic = 'tuic://$_id:p@example.com:443#second';

Matcher _throws(String code, [String text = '']) => throwsA(
  isA<V2rayBoxException>()
      .having((e) => e.code, 'code', code)
      .having((e) => e.message, 'message', contains(text)),
);

void main() {
  late FakePlatform platform;
  late V2rayBox box;

  setUp(() async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    platform = FakePlatform();
    box = V2rayBox.forPlatform(platform);
    await box.initialize();
  });
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('V2rayBox() is the singleton', () {
    expect(V2rayBox(), same(V2rayBox.instance));
  });

  test('the running connection can be read, also by a new instance', () async {
    expect(await box.getActiveConnection(), isNull);
    await box.setCoreEngine(CoreEngine.singbox);
    await box.setServiceMode(VpnMode.proxy);
    await box.setConfigOptions(const ConfigOptions(socksPort: 0, httpPort: 0));
    final asked = DateTime.now();
    await box.connect(_vless);

    final active = (await box.getActiveConnection())!;
    expect(active.engine, CoreEngine.singbox);
    expect(active.mode, VpnMode.proxy);
    expect(active.profiles.single.name, 'first');
    expect(active.localProxy.anySocksPort, isNonZero);
    expect(active.startedAt!.isBefore(asked), isFalse);

    final next = V2rayBox.forPlatform(platform);
    await next.initialize();
    final resumed = (await next.getActiveConnection())!;
    expect(resumed.profiles.single.name, 'first');
    expect(resumed.localProxy.anySocksPort, active.localProxy.anySocksPort);
    expect(resumed.startedAt, active.startedAt);

    await box.disconnect();
    expect(await box.getActiveConnection(), isNull);
  });

  test('CoreEngine.ofConfig tells the cores apart', () {
    CoreEngine? of(String key, String field) => CoreEngine.ofConfig({
      key: [
        {field: 'x'},
      ],
    });
    expect(of('outbounds', 'protocol'), CoreEngine.xray);
    expect(of('inbounds', 'type'), CoreEngine.singbox);
    expect(of('log', 'type'), isNull);
  });

  group('settings', () {
    test(
      'the mode defaults to VPN on mobile and to proxy on desktop',
      () async {
        expect(await box.getServiceMode(), VpnMode.vpn);
        for (final (target, mode) in [
          (TargetPlatform.iOS, VpnMode.vpn),
          (TargetPlatform.macOS, VpnMode.proxy),
          (TargetPlatform.windows, VpnMode.proxy),
          (TargetPlatform.linux, VpnMode.proxy),
        ]) {
          debugDefaultTargetPlatformOverride = target;
          final fresh = V2rayBox.forPlatform(FakePlatform());
          await fresh.initialize();
          expect(await fresh.getServiceMode(), mode, reason: '$target');
        }
        debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
        await box.setServiceMode(VpnMode.vpn);
        expect(await box.getServiceMode(), VpnMode.vpn);
      },
    );

    test('survive a new instance', () async {
      await box.setCoreEngine(CoreEngine.singbox);
      await box.setServiceMode(VpnMode.proxy);
      await box.setConfigOptions(const ConfigOptions(allowLan: true));
      await box.setPerAppProxyMode(PerAppProxyMode.exclude);
      await box.setPerAppProxyList(['a'], PerAppProxyMode.exclude);
      await box.setPerAppProxyList(['b'], PerAppProxyMode.include);
      await box.setNotificationOptions(
        const NotificationOptions(title: 'T', showSpeed: false),
      );

      final next = V2rayBox.forPlatform(platform);
      platform.setups.clear();
      await next.initialize();
      expect(await next.getCoreEngine(), CoreEngine.singbox);
      expect(await next.getServiceMode(), VpnMode.proxy);
      expect(next.configOptions.allowLan, isTrue);
      expect(await next.getPerAppProxyMode(), PerAppProxyMode.exclude);
      expect(await next.getPerAppProxyList(PerAppProxyMode.exclude), ['a']);
      expect(await next.getPerAppProxyList(PerAppProxyMode.include), ['b']);
      expect(platform.setups.last.notification.title, 'T');
      expect(platform.setups.last.notification.showSpeed, isFalse);
    });

    test('damaged values fall back to the defaults', () async {
      platform.settings['config_options'] = '{oops';
      platform.settings['notification'] = '[]';
      platform.session = 'nonsense';
      final next = V2rayBox.forPlatform(platform);
      await next.initialize();
      expect(next.configOptions.toJson(), const ConfigOptions().toJson());
    });
  });

  group('connect', () {
    test('sends the selected engine, mode, name and per-app list', () async {
      await box.setPerAppProxyMode(PerAppProxyMode.include);
      await box.setPerAppProxyList(['x'], PerAppProxyMode.include);
      await box.connect(_vless);
      final request = platform.started.single;
      expect(request.engine, CoreEngine.xray);
      expect(request.mode, VpnMode.vpn);
      expect(request.name, 'first');
      expect(request.tun, isNotNull);
      expect(request.perApp.packages, ['x']);
      expect(await box.getActiveConfig(), request.config);
      await box.disconnect();
      expect(await box.getActiveConfig(), '');
    });

    test('an unsupported profile fails before the platform', () async {
      await expectLater(
        box.connect(_tuic),
        _throws(V2rayBoxErrorCode.unsupported, 'sing-box'),
      );
      expect(platform.started, isEmpty);
      await box.connect(_tuic, engine: CoreEngine.singbox);
      expect(platform.started.single.engine, CoreEngine.singbox);
      expect(platform.started.single.bridgeConfig, isNotNull);
    });

    test('bad input is reported as such', () async {
      await expectLater(
        box.connect('nonsense'),
        _throws(V2rayBoxErrorCode.invalidConfig),
      );
      await expectLater(
        box.connectProfiles([]),
        _throws(V2rayBoxErrorCode.invalidConfig),
      );
      await expectLater(
        box.connectWithJson('{oops'),
        _throws(V2rayBoxErrorCode.invalidConfig),
      );
    });

    test('groups that a core lacks name the other one', () async {
      final two = [ProxyProfile.parse(_vless), ProxyProfile.parse(_vless)];
      await expectLater(
        box.connectProfiles(two, group: OutboundGroupType.selector),
        _throws(V2rayBoxErrorCode.unsupported, 'singbox'),
      );
      await expectLater(
        box.connectProfiles(
          two,
          group: OutboundGroupType.loadBalance,
          engine: CoreEngine.singbox,
        ),
        _throws(V2rayBoxErrorCode.unsupported, 'xray'),
      );
    });

    test('port 0 becomes a free port', () async {
      await box.setConfigOptions(
        const ConfigOptions(socksPort: 0, httpPort: 0),
      );
      await box.connect(_vless);
      final ports = platform.started.single.localProxy;
      expect({ports.socksPort, ports.httpPort, 0}.length, 3);
    });

    test(
      'missing geo data is reported before the core trips over it',
      () async {
        await box.setConfigOptions(
          const ConfigOptions(routing: RoutingOptions(blockAds: true)),
        );
        await expectLater(
          box.connect(_vless),
          _throws(V2rayBoxErrorCode.invalidConfig, 'geoAssets.update()'),
        );
        // sing-box downloads its own rule sets.
        await box.connect(_vless, engine: CoreEngine.singbox);
      },
    );

    test('JSON picks its engine by itself', () async {
      await box.connectWithJson('{"outbounds":[{"type":"direct","tag":"d"}]}');
      expect(platform.started.last.engine, CoreEngine.singbox);
      await box.connectWithJson('{"outbounds":[{"protocol":"freedom"}]}');
      expect(platform.started.last.engine, CoreEngine.xray);
      expect(await box.checkConfigJson('{oops'), contains('JSON'));
      expect(
        await box.checkConfigJson('{"outbounds":[{"type":"direct"}]}'),
        'checked by singbox',
      );
    });
  });

  group('restart', () {
    test('uses the current options with the same servers', () async {
      await box.connectProfile(
        ProxyProfile.parse(_vless),
        detour: ProxyProfile.parse('socks://10.0.0.1:1080'),
      );
      await box.setConfigOptions(
        box.configOptions.copyWith(ipv6Mode: Ipv6Mode.preferIpv6),
      );
      await box.restart();
      expect(platform.started, hasLength(2));
      expect(platform.started.first.tun!.address6, isNull);
      expect(platform.started.last.tun!.address6, isNotNull);
      expect(platform.started.last.config, contains('10.0.0.1'));
    });

    test('works for a session found after the app was restarted', () async {
      await box.connect(_vless);
      final next = V2rayBox.forPlatform(platform);
      await next.initialize();
      expect(await next.getActiveConfig(), platform.started.single.config);
      await next.restart();
      expect(platform.started, hasLength(2));
    });

    test('without a connection says so', () {
      expect(box.restart(), _throws(V2rayBoxErrorCode.startFailed));
    });
  });

  test('buildConfig is what connect runs, apart from per-start values', () {
    final config =
        jsonDecode(box.buildConfig([ProxyProfile.parse(_vless)]))
            as Map<String, dynamic>;
    expect(config['outbounds'], isNotEmpty);
    expect(
      () => box.buildConfig([ProxyProfile.parse(_tuic)]),
      _throws(V2rayBoxErrorCode.unsupported),
    );
  });

  test('ping without an auxiliary core falls back to TCP', () async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final open = 'trojan://p@127.0.0.1:${server.port}#open';
    final udp = 'hy2://p@127.0.0.1:${server.port}#udp';
    final arrived = <String>[];
    box.watchPingResults().listen((r) => arrived.add(r.link));
    final delays = await box.pingAll([open, udp, 'broken', open]);
    expect(delays.keys, [open, udp, 'broken']);
    expect(delays[open], greaterThanOrEqualTo(0));
    expect(delays[udp], -1);
    expect(delays['broken'], -1);
    await server.close();
    expect(await box.ping(open, mode: PingMode.tcp), -1);
    await Future<void>.delayed(Duration.zero);
    expect(arrived, unorderedEquals([open, udp, open]));
  });

  test('1.x names forward', () async {
    // ignore_for_file: deprecated_member_use_from_same_package
    expect(box.isValidConfigLink(_vless), isTrue);
    expect(box.isValidConfigLink('x'), isFalse);
    expect(box.parseConfigLink(_vless).name, 'first');
    expect(await box.generateConfig(_vless), startsWith('{'));
    expect(await box.formatBytes(2048), '2.0 KB');
    await box.setDebugMode(true);
    expect(await box.getDebugMode(), isTrue);
    await box.setPingTestUrl('https://t.test');
    expect(await box.getPingTestUrl(), 'https://t.test');
    await box.setNotificationTitle('T');
    await box.setNotificationStopButtonText('S');
    expect(platform.setups.last.notification.title, 'T');
    expect(platform.setups.last.notification.stopButtonText, 'S');
  });
}
