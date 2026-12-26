import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:v2ray_box/src/config/connection_spec.dart';
import 'package:v2ray_box/src/config/singbox_outbound.dart';
import 'package:v2ray_box/src/config/xray_config.dart';
import 'package:v2ray_box/v2ray_box.dart';

const _id = 'b831381d-6324-4d53-ad4f-8cda48b30811';

void main() {
  const links =
      '# comment\n'
      'trojan://p@a.com:443#one\r\n'
      '\n'
      'broken://x\n'
      'vless://$_id@b.com:443?security=tls#two';

  test('plain and base64 link lists, skipping what is broken', () {
    for (final body in [
      links,
      base64.encode(utf8.encode(links)),
      base64Url.encode(utf8.encode(links)).replaceAll('=', ''),
      // Wrapped at 76 columns, as MIME encoders do.
      base64
          .encode(utf8.encode(links))
          .replaceAllMapped(RegExp('.{76}'), (m) => '${m[0]}\n'),
      '\uFEFF$links',
    ]) {
      expect(ProxyProfile.parseAll(body).map((p) => p.name), ['one', 'two']);
    }
  });

  test('garbage gives an empty list', () {
    for (final body in ['', '<html>', '{}', '[]', '{oops', 'null', '[1, {}]']) {
      expect(ProxyProfile.parseAll(body), isEmpty, reason: body);
    }
  });

  /// Profiles that survive a trip through a core's own JSON unchanged.
  final profiles = [
    'vless://$_id@a.com:443?flow=xtls-rprx-vision&security=reality&sni=s.com'
        '&fp=chrome&pbk=K&sid=ab#v',
    'vless://$_id@a.com:443?type=ws&host=h.com&path=%2Fws%3Fed%3D2048'
        '&security=tls&sni=s.com&alpn=http%2F1.1#ws',
    'vless://$_id@a.com:443?type=grpc&serviceName=svc&security=tls&sni=s.com#g',
    'trojan://p@a.com:443?type=httpupgrade&host=h.com&path=%2Fu&sni=s.com#t',
    'ss://YWVzLTI1Ni1nY206cGFzcw@1.2.3.4:8388#s',
    'hy2://pw@a.com:443?sni=s.com&obfs=salamander&obfs-password=o'
        '&mport=2000-3000&hop-interval=20#h',
    'wireguard://k@1.2.3.4:51820?publickey=p&address=10.0.0.2%2F32'
        '&reserved=1,2,3&mtu=1280#w',
    'socks://dXNlcjpwYXNz@1.2.3.4:1080#so',
  ].map(ProxyProfile.parse).toList();

  Map<String, dynamic> plain(ProxyProfile p) {
    final json = p.toJson()..remove('name');
    // Hysteria2 always speaks h3 and a WebSocket http/1.1, so the builders
    // write it even when the link did not.
    (json['tls'] as Map).remove('alpn');
    return json;
  }

  test('sing-box JSON gives back the profiles it was built from', () {
    final nodes = SingboxOutbounds();
    for (final (i, p) in profiles.indexed) {
      nodes.add(p, 'node-$i', const ConfigOptions());
    }
    final parsed = ProxyProfile.parseAll(
      jsonEncode({
        'outbounds': [
          {
            'type': 'selector',
            'tag': 'select',
            'outbounds': ['node-0'],
          },
          ...nodes.outbounds,
          {'type': 'direct', 'tag': 'direct'},
        ],
        'endpoints': nodes.endpoints,
      }),
    );
    expect(parsed.length, profiles.length);
    for (final (i, p) in profiles.indexed) {
      final match = parsed.firstWhere((q) => q.name == 'node-$i');
      expect(plain(match), plain(p));
    }
  });

  test('Xray JSON gives back the profiles it was built from', () {
    for (final p in profiles) {
      final config = buildXrayConfig(
        ConnectionSpec(
          engine: CoreEngine.xray,
          mode: VpnMode.proxy,
          platform: TargetPlatform.linux,
          profiles: [p],
        ),
      );
      final parsed = ProxyProfile.parseAll(
        jsonEncode([
          {'remarks': 'named', ...config},
        ]),
      );
      expect(parsed.single.name, 'named');
      expect(plain(parsed.single), plain(p));
    }
  });

  test('the vnext and servers forms that Xray dropped still parse', () {
    final parsed = ProxyProfile.parseAll(
      jsonEncode({
        'outbounds': [
          {
            'tag': 'a',
            'protocol': 'vless',
            'settings': {
              'vnext': [
                {
                  'address': 'a.com',
                  'port': 443,
                  'users': [
                    {'id': _id, 'encryption': 'none', 'flow': ''},
                  ],
                },
              ],
            },
            'streamSettings': {
              'network': 'ws',
              'security': 'tls',
              'tlsSettings': {'serverName': 's.com', 'allowInsecure': false},
              'wsSettings': {
                'path': '/ws',
                'headers': {'Host': 'h.com'},
              },
            },
          },
          {
            'tag': 'b',
            'protocol': 'trojan',
            'settings': {
              'servers': [
                {'address': 'b.com', 'port': 443, 'password': 'p'},
              ],
            },
          },
          {'protocol': 'freedom', 'tag': 'direct'},
        ],
      }),
    );
    expect(parsed.map((p) => p.address), ['a.com', 'b.com']);
    expect(parsed.first.username, _id);
    expect(parsed.first.transport.host, 'h.com');
    expect(parsed.first.supports(CoreEngine.xray), isTrue);
    expect(parsed.last.password, 'p');
  });

  test('chains keep their hops; a loop does not hang', () {
    final parsed = ProxyProfile.parseAll(
      jsonEncode({
        'outbounds': [
          {
            'type': 'trojan',
            'tag': 'exit',
            'server': 'a.com',
            'server_port': 443,
            'password': 'p',
            'detour': 'hop',
          },
          {
            'type': 'socks',
            'tag': 'hop',
            'server': 'b.com',
            'server_port': 1080,
          },
          {
            'type': 'socks',
            'tag': 'x',
            'server': 'c.com',
            'server_port': 1,
            'detour': 'x',
          },
          {
            'type': 'socks',
            'tag': 'y',
            'server': 'd.com',
            'server_port': 1,
            'detour': 'x',
          },
        ],
      }),
    );
    expect(parsed.map((p) => p.name), ['exit', 'y']);
    expect(parsed.first.detour!.address, 'b.com');
  });

  test('what a profile cannot hold stays a raw outbound', () {
    final parsed = ProxyProfile.parseAll(
      jsonEncode({
        'outbounds': [
          {'type': 'tor', 'tag': 'tor'},
          {
            'type': 'trojan',
            'tag': 'pinned',
            'server': 'a.com',
            'server_port': 443,
            'password': 'p',
            'brand_new_field': true,
          },
        ],
      }),
    );
    expect(parsed.every((p) => p.protocol == ProxyProtocol.custom), isTrue);
    expect(parsed.last.rawOutbound!['brand_new_field'], isTrue);
    expect(parsed.last.supports(CoreEngine.singbox), isTrue);
    expect(parsed.last.supports(CoreEngine.xray), isFalse);
  });
}
