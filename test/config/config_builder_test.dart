import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:v2ray_box/src/config/config_builder.dart';
import 'package:v2ray_box/src/config/connection_spec.dart';
import 'package:v2ray_box/v2ray_box.dart';

final _profile = ProxyProfile.parse(
  'vless://b831381d-6324-4d53-ad4f-8cda48b30811@example.com:443'
  '?security=tls&type=ws&path=%2Fws#n',
);

StartRequest _build(
  CoreEngine engine,
  TargetPlatform platform,
  VpnMode mode, {
  ConfigOptions options = const ConfigOptions(),
  List<ProxyProfile>? profiles,
  OutboundGroupType group = OutboundGroupType.urlTest,
  String? rawConfig,
}) => buildStartRequest(
  ConnectionSpec(
    engine: engine,
    platform: platform,
    mode: mode,
    profiles: rawConfig == null ? profiles ?? [_profile] : const [],
    rawConfig: rawConfig,
    options: options,
    group: group,
    statsPort: 9999,
    secret: 'secret',
    dataDirectory: '/data',
  ),
);

Map<String, dynamic> _config(StartRequest r) =>
    jsonDecode(r.config) as Map<String, dynamic>;

List<String> _inboundTags(StartRequest r) => [
  for (final i in _config(r)['inbounds'] as List) (i as Map)['tag'] as String,
];

void main() {
  const vpn = VpnMode.vpn;
  const proxy = VpnMode.proxy;
  const xray = CoreEngine.xray;
  const singbox = CoreEngine.singbox;

  test('inbounds follow the target table', () {
    for (final (engine, platform, mode, tags) in [
      (xray, TargetPlatform.android, vpn, ['tun-in', 'socks-in', 'http-in']),
      (xray, TargetPlatform.android, proxy, ['socks-in', 'http-in']),
      (singbox, TargetPlatform.android, vpn, ['mixed-in']),
      (singbox, TargetPlatform.android, proxy, ['mixed-in']),
      (xray, TargetPlatform.iOS, vpn, ['tun-in', 'socks-in', 'http-in']),
      (singbox, TargetPlatform.iOS, vpn, ['tun-in', 'mixed-in']),
      (xray, TargetPlatform.windows, proxy, ['socks-in', 'http-in']),
      (singbox, TargetPlatform.linux, proxy, ['mixed-in']),
      (xray, TargetPlatform.linux, vpn, ['tun-in', 'socks-in', 'http-in']),
      (singbox, TargetPlatform.macOS, vpn, ['tun-in', 'mixed-in']),
    ]) {
      final r = _build(engine, platform, mode);
      expect(_inboundTags(r), tags, reason: '$engine $platform $mode');
      expect(r.tun != null, mode == vpn);
      expect(
        r.bridgeConfig != null,
        engine == singbox && platform == TargetPlatform.android && mode == vpn,
      );
    }
  });

  test('Android Xray names the tunnel and tracks connections', () {
    final request = _build(xray, TargetPlatform.android, vpn);
    final config = _config(request);
    final tun = (config['inbounds'] as List).first as Map;
    expect(tun['settings'], {'name': 'xray0', 'mtu': 1500});
    for (final mode in VpnMode.values) {
      expect(_config(_build(xray, TargetPlatform.android, mode))['env'], {
        'xray.location.asset': '/data',
        'libxray.conntrack': 'true',
      });
    }

    final bridge =
        jsonDecode(_build(singbox, TargetPlatform.android, vpn).bridgeConfig!)
            as Map<String, dynamic>;
    expect(((bridge['inbounds'] as List).single as Map)['settings'], {
      'name': 'xray0',
      'mtu': 1500,
    });
    expect(bridge, isNot(contains('env')));

    final ios = _config(_build(xray, TargetPlatform.iOS, vpn));
    expect(ios['env'], {
      'xray.location.asset': '/data',
      'libxray.conntrack': 'true',
    });
    expect(
      ((ios['inbounds'] as List).first as Map)['settings'],
      isNot(contains('name')),
    );
    expect(
      _config(_build(xray, TargetPlatform.macOS, vpn))['env'],
      isNot(contains('libxray.conntrack')),
    );
  });

  test('iOS: IPv6 cannot leak and the LAN stays outside the tunnel', () {
    const blocked = {
      'ip': ['::/0'],
      'outboundTag': 'block',
    };
    List<dynamic> rules(TargetPlatform platform, ConfigOptions options) =>
        (_config(_build(xray, platform, vpn, options: options))['routing']
                as Map)['rules']
            as List;
    const withIpv6 = ConfigOptions(ipv6Mode: Ipv6Mode.preferIpv4);
    expect(
      rules(TargetPlatform.iOS, const ConfigOptions()),
      contains(equals(blocked)),
    );
    expect(
      rules(TargetPlatform.iOS, withIpv6),
      isNot(contains(equals(blocked))),
    );
    expect(
      rules(TargetPlatform.android, const ConfigOptions()),
      isNot(contains(equals(blocked))),
    );

    Map<dynamic, dynamic> tun(
      TargetPlatform platform, {
      bool bypassLan = true,
    }) =>
        (_config(
                      _build(
                        singbox,
                        platform,
                        vpn,
                        options: ConfigOptions(
                          routing: RoutingOptions(bypassLan: bypassLan),
                        ),
                      ),
                    )['inbounds']
                    as List)
                .firstWhere((i) => (i as Map)['type'] == 'tun')
            as Map;
    expect(
      tun(TargetPlatform.iOS)['route_exclude_address'],
      containsAll(['192.168.0.0/16', 'fe80::/10']),
    );
    expect(
      tun(TargetPlatform.iOS, bypassLan: false),
      isNot(contains('route_exclude_address')),
    );
    expect(tun(TargetPlatform.macOS), isNot(contains('route_exclude_address')));
  });

  test('a raw config on Android gets a tunnel name but keeps its own', () {
    Object? nameOf(Map<String, Object?> settings) {
      final r = _build(
        xray,
        TargetPlatform.android,
        vpn,
        rawConfig: jsonEncode({
          'inbounds': [
            {'protocol': 'tun', 'settings': settings},
          ],
          'outbounds': [
            {'protocol': 'socks', 'tag': 'x'},
          ],
        }),
      );
      final tun = (_config(r)['inbounds'] as List).firstWhere(
        (i) => (i as Map)['protocol'] == 'tun',
      );
      return ((tun as Map)['settings'] as Map)['name'];
    }

    expect(nameOf({'mtu': 1400}), 'xray0');
    expect(nameOf({'name': 'mine'}), 'mine');
  });

  test('a raw config: the login guards only a port this package added', () {
    const options = ConfigOptions(proxyUsername: 'u', proxyPassword: 'p');
    StartRequest raw(CoreEngine engine, List<Object> inbounds) => _build(
      engine,
      TargetPlatform.android,
      vpn,
      options: options,
      rawConfig: jsonEncode({
        'inbounds': inbounds,
        'outbounds': [
          engine == xray
              ? {'protocol': 'socks', 'tag': 'x'}
              : {
                  'type': 'socks',
                  'tag': 'x',
                  'server': 'a.b',
                  'server_port': 1,
                },
        ],
      }),
    );
    Map<dynamic, dynamic> bridgeServer(StartRequest r) =>
        (((jsonDecode(r.bridgeConfig!) as Map)['outbounds'] as List).single
                as Map)['settings']
            as Map;

    for (final engine in CoreEngine.values) {
      final added = raw(engine, []);
      expect(added.localProxy.username, 'u');
      expect(added.localProxy.password, 'p');
    }
    final bridged = raw(singbox, []);
    expect(bridgeServer(bridged)['user'], 'u');
    expect(bridgeServer(bridged)['pass'], 'p');
    expect(bridgeServer(bridged)['port'], bridged.localProxy.anySocksPort);

    final own = raw(singbox, [
      {'type': 'mixed', 'listen': '127.0.0.1', 'listen_port': 1234},
    ]);
    expect(own.localProxy.username, isEmpty);
    expect(bridgeServer(own), isNot(contains('user')));
    expect(bridgeServer(own)['port'], 1234);
    expect(
      raw(xray, [
        {'protocol': 'socks', 'port': 1234},
      ]).localProxy.username,
      isEmpty,
    );
  });

  test('default options need no geo data and no system resolver', () {
    expect(const RoutingOptions().needsGeoData, isFalse);
    for (final engine in CoreEngine.values) {
      for (final platform in TargetPlatform.values) {
        final text = _build(engine, platform, vpn).config;
        expect(text, isNot(contains('geoip')));
        expect(text, isNot(contains('geosite')));
        expect(text, isNot(contains('localhost')));
        expect(text, isNot(contains('"type":"local"')));
      }
    }
  });

  test('the session rebuilds the same request', () {
    final request = _build(
      singbox,
      TargetPlatform.android,
      vpn,
      profiles: [_profile, _profile],
      group: OutboundGroupType.selector,
      options: const ConfigOptions(allowLan: true, ipv6Mode: Ipv6Mode.only),
    );
    final again = buildStartRequest(
      ConnectionSpec.fromJson(
        jsonDecode(request.session) as Map<String, dynamic>,
      ),
    );
    expect(again.toMap(), request.toMap());
  });

  test('a host name as direct DNS is refused with the reason', () {
    expect(
      () => _build(
        xray,
        TargetPlatform.macOS,
        proxy,
        options: const ConfigOptions(dns: DnsOptions(direct: 'dns.google')),
      ),
      throwsA(
        isA<V2rayBoxException>().having(
          (e) => e.message,
          'message',
          contains('must be an IP address'),
        ),
      ),
    );
  });

  test('a raw config that is not JSON is refused', () {
    expect(
      () => _build(xray, TargetPlatform.macOS, proxy, rawConfig: '{oops'),
      throwsA(isA<V2rayBoxException>()),
    );
  });
}
