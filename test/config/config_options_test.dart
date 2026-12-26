import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:v2ray_box/v2ray_box.dart';

void main() {
  const changed = ConfigOptions(
    logLevel: LogLevel.debug,
    socksPort: 0,
    httpPort: 1,
    allowLan: true,
    proxyUsername: 'u',
    proxyPassword: 'p',
    ipv6Mode: Ipv6Mode.only,
    sniffing: false,
    sniffRouteOnly: true,
    dns: DnsOptions(remote: 'tcp://9.9.9.9', direct: '9.9.9.9', fakeDns: true),
    routing: RoutingOptions(
      bypassLan: false,
      directRegion: 'ir',
      blockAds: true,
      blockQuic: true,
      rules: [
        RoutingRule(
          name: 'r',
          enabled: false,
          target: RouteTarget.block,
          domains: ['a'],
          ips: ['1.1.1.1'],
          ports: ['1-2'],
          network: 'udp',
          protocols: ['quic'],
        ),
      ],
    ),
    tun: TunOptions(mtu: 9000, stack: TunStack.gvisor, strictRoute: false),
    mux: MuxOptions(
      enabled: true,
      maxStreams: 4,
      protocol: 'smux',
      padding: true,
    ),
    fragment: FragmentOptions(
      enabled: true,
      packets: '1-3',
      length: '1-2',
      delay: '3-4',
      noise: true,
      noiseLength: '5-6',
      noiseDelay: '7-8',
    ),
    connectionTestUrl: 'https://x.test',
    connectionTestInterval: Duration(seconds: 5),
    systemProxy: false,
  );

  /// Every leaf of [a] differs from the one in [b], so the round trip below
  /// cannot pass by falling back to a default.
  void expectAllDiffer(Map<String, dynamic> a, Map<String, dynamic> b) {
    for (final key in a.keys) {
      if (a[key] is Map) {
        expectAllDiffer(
          a[key] as Map<String, dynamic>,
          b[key] as Map<String, dynamic>,
        );
      } else {
        expect(jsonEncode(a[key]), isNot(jsonEncode(b[key])), reason: key);
      }
    }
  }

  test('JSON round trip keeps every field', () {
    expectAllDiffer(changed.toJson(), const ConfigOptions().toJson());
    final restored = ConfigOptions.fromJson(
      jsonDecode(jsonEncode(changed)) as Map<String, dynamic>,
    );
    expect(restored.toJson(), changed.toJson());
  });

  test('missing keys take their defaults', () {
    expect(
      ConfigOptions.fromJson(const {}).toJson(),
      const ConfigOptions().toJson(),
    );
  });

  test('copyWith without arguments changes nothing', () {
    expect(changed.copyWith().toJson(), changed.toJson());
    expect(changed.copyWith(socksPort: 5).socksPort, 5);
    expect(changed.routing.copyWith(directRegion: '').directRegion, isNull);
  });
}
