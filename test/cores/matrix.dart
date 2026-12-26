import 'package:v2ray_box/v2ray_box.dart';

import 'cores.dart';
import 'keys.dart';

/// One protocol x transport x security combination.
class Combination {
  const Combination(
    this.name,
    this.link, {
    this.xrayServer,
    this.singboxServer,
    this.options = const ConfigOptions(),
    this.isUdp = false,
    this.fetchHost = TestSite.host,
  });

  final String name;

  /// Share link; `{port}` is the server port and `{tls}` the TLS parameters
  /// that make the client accept the test certificate.
  final String link;

  /// Inbound of the server, without tag, listen address and port.
  final Map<String, Object?>? xrayServer;
  final Map<String, Object?>? singboxServer;

  final ConfigOptions options;

  /// The server listens on UDP, so its port cannot be probed over TCP.
  final bool isUdp;

  /// WireGuard-like tunnels carry packets, so the client needs an address.
  final String fetchHost;
}

List<Combination> buildMatrix(TestKeys k) {
  final xrayTls = {
    'security': 'tls',
    'tlsSettings': {
      'certificates': [
        {'certificateFile': k.certificatePath, 'keyFile': k.keyPath},
      ],
    },
  };
  final xrayReality = {
    'security': 'reality',
    'realitySettings': {
      'target': '127.0.0.1:${k.realityTarget.port}',
      'serverNames': [serverName],
      'privateKey': k.realityPrivate,
      'shortIds': ['0123456789abcdef'],
    },
  };
  final sbTls = {
    'enabled': true,
    'server_name': serverName,
    'certificate_path': k.certificatePath,
    'key_path': k.keyPath,
  };
  final reality =
      'security=reality&sni=$serverName&fp=chrome&pbk=${k.realityPublic}'
      '&sid=0123456789abcdef';

  Map<String, Object?> vless(
    Map<String, Object?> stream, {
    String flow = '',
    String decryption = 'none',
  }) => {
    'protocol': 'vless',
    'settings': {
      'users': [
        {'id': uuid, 'flow': flow},
      ],
      'decryption': decryption,
    },
    'streamSettings': stream,
  };
  Map<String, Object?> vmess(Map<String, Object?> stream) => {
    'protocol': 'vmess',
    'settings': {
      'users': [
        {'id': uuid},
      ],
    },
    'streamSettings': stream,
  };
  Map<String, Object?> trojan(Map<String, Object?> stream) => {
    'protocol': 'trojan',
    'settings': {
      'users': [
        {'password': 'secret'},
      ],
    },
    'streamSettings': stream,
  };
  final httpHeader = {
    'method': 'raw',
    'rawSettings': {
      'header': {'type': 'http'},
    },
  };
  final ws = {
    'method': 'ws',
    'wsSettings': {'path': '/ws'},
  };
  final grpc = {
    'method': 'grpc',
    'grpcSettings': {'serviceName': 'svc'},
  };
  final upgrade = {
    'method': 'httpupgrade',
    'httpupgradeSettings': {'path': '/up'},
  };
  Map<String, Object?> xhttp([String mode = 'auto']) => {
    'method': 'xhttp',
    'xhttpSettings': {'path': '/x', 'mode': mode},
  };
  final kcp = {
    'method': 'kcp',
    'finalmask': {
      'udp': [
        {'type': 'mkcp-legacy'},
      ],
    },
  };
  final kcpSeed = {
    'method': 'kcp',
    'finalmask': {
      'udp': [
        {
          'type': 'mkcp-legacy',
          'settings': {'value': 'seed'},
        },
        {
          'type': 'mkcp-legacy',
          'settings': {'header': 'wechat'},
        },
      ],
    },
  };
  const raw = {'method': 'raw'};

  String link(String scheme, String user, String query) =>
      '$scheme://$user@127.0.0.1:{port}?$query#test';
  Map<String, Object?> hysteria2({Map<String, Object?>? mask}) => {
    'protocol': 'hysteria',
    'settings': {
      'version': 2,
      'users': [
        {'auth': 'secret'},
      ],
    },
    'streamSettings': {
      'method': 'hysteria',
      'hysteriaSettings': {'version': 2},
      ...xrayTls,
      'finalmask': ?mask,
    },
  };

  return [
    // VLESS
    Combination(
      'vless raw none',
      link('vless', uuid, 'encryption=none'),
      xrayServer: vless(raw),
      singboxServer: {
        'type': 'vless',
        'users': [
          {'uuid': uuid},
        ],
      },
    ),
    Combination(
      'vless raw tls',
      link('vless', uuid, 'encryption=none&fp=chrome&{tls}'),
      xrayServer: vless({...raw, ...xrayTls}),
    ),
    Combination(
      'vless raw tls vision',
      link('vless', uuid, 'encryption=none&flow=xtls-rprx-vision&{tls}'),
      xrayServer: vless({...raw, ...xrayTls}, flow: 'xtls-rprx-vision'),
    ),
    Combination(
      'vless raw reality vision',
      link('vless', uuid, 'flow=xtls-rprx-vision&$reality'),
      xrayServer: vless({...raw, ...xrayReality}, flow: 'xtls-rprx-vision'),
    ),
    Combination(
      'vless raw reality ML-DSA-65',
      link('vless', uuid, '$reality&pqv=${k.mldsaVerify}&spx=%2F'),
      xrayServer: vless({
        ...raw,
        'security': 'reality',
        'realitySettings': {
          ...xrayReality['realitySettings']! as Map<String, Object?>,
          'mldsa65Seed': k.mldsaSeed,
        },
      }),
    ),
    Combination(
      'vless raw ML-KEM-768 encryption',
      link('vless', uuid, 'encryption=${k.vlessEncryption}'),
      xrayServer: vless(raw, decryption: k.vlessDecryption),
    ),
    Combination(
      'vless raw http header',
      link('vless', uuid, 'type=tcp&headerType=http&host=a.test&path=%2F'),
      xrayServer: vless(httpHeader),
    ),
    Combination(
      'vless ws none',
      link('vless', uuid, 'type=ws&path=%2Fws&host=cdn.test'),
      xrayServer: vless(ws),
    ),
    Combination(
      'vless ws tls early data',
      link('vless', uuid, 'type=ws&path=%2Fws%3Fed%3D2048&fp=chrome&{tls}'),
      xrayServer: vless({...ws, ...xrayTls}),
    ),
    Combination(
      'vless grpc tls',
      link('vless', uuid, 'type=grpc&serviceName=svc&mode=gun&{tls}'),
      xrayServer: vless({...grpc, ...xrayTls}),
    ),
    Combination(
      'vless grpc reality',
      link('vless', uuid, 'type=grpc&serviceName=svc&$reality'),
      xrayServer: vless({...grpc, ...xrayReality}),
    ),
    Combination(
      'vless httpupgrade tls',
      link('vless', uuid, 'type=httpupgrade&path=%2Fup&host=c.test&{tls}'),
      xrayServer: vless({...upgrade, ...xrayTls}),
    ),
    Combination(
      'vless xhttp none',
      link('vless', uuid, 'type=xhttp&path=%2Fx&mode=packet-up'),
      xrayServer: vless(xhttp()),
    ),
    Combination(
      'vless xhttp tls extra',
      link(
        'vless',
        uuid,
        'type=xhttp&path=%2Fx&mode=stream-up&alpn=h2'
            '&extra=%7B%22xPaddingBytes%22%3A%22100-1000%22%7D&{tls}',
      ),
      xrayServer: vless({...xhttp(), ...xrayTls}),
    ),
    Combination(
      'vless xhttp reality',
      link('vless', uuid, 'type=xhttp&path=%2Fx&$reality'),
      xrayServer: vless({...xhttp(), ...xrayReality}),
    ),
    Combination(
      'vless kcp',
      link('vless', uuid, 'type=kcp'),
      xrayServer: vless(kcp),
      isUdp: true,
    ),
    Combination(
      'vless kcp seed and header',
      link('vless', uuid, 'type=kcp&seed=seed&headerType=wechat-video'),
      xrayServer: vless(kcpSeed),
      isUdp: true,
    ),
    Combination(
      'vless ws tls ech',
      link(
        'vless',
        uuid,
        'type=ws&path=%2Fws&fp=chrome'
            '&ech=${Uri.encodeQueryComponent(k.echConfig)}&{tls}',
      ),
      singboxServer: {
        'type': 'vless',
        'users': [
          {'uuid': uuid},
        ],
        'tls': {
          ...sbTls,
          'ech': {
            'enabled': true,
            'key': [
              '-----BEGIN ECH KEYS-----',
              k.echKey,
              '-----END ECH KEYS-----',
            ],
          },
        },
        'transport': {'type': 'ws', 'path': '/ws'},
      },
    ),
    Combination(
      'vless http/2 tls',
      link('vless', uuid, 'type=http&path=%2Fh2&host=$serverName&{tls}'),
      singboxServer: {
        'type': 'vless',
        'users': [
          {'uuid': uuid},
        ],
        'tls': sbTls,
        'transport': {'type': 'http', 'path': '/h2'},
      },
    ),
    Combination(
      'vless quic tls',
      link('vless', uuid, 'type=quic&{tls}'),
      singboxServer: {
        'type': 'vless',
        'users': [
          {'uuid': uuid},
        ],
        'tls': sbTls,
        'transport': {'type': 'quic'},
      },
      isUdp: true,
    ),
    Combination(
      'vless raw tls fragment',
      link('vless', uuid, 'fp=chrome&{tls}'),
      xrayServer: vless({...raw, ...xrayTls}),
      options: const ConfigOptions(fragment: FragmentOptions(enabled: true)),
    ),
    Combination(
      'vless raw reality fragment',
      link('vless', uuid, reality),
      xrayServer: vless({...raw, ...xrayReality}),
      options: const ConfigOptions(fragment: FragmentOptions(enabled: true)),
    ),
    Combination(
      'vless raw tls mux (Xray)',
      link('vless', uuid, 'encryption=${k.vlessEncryption}'),
      xrayServer: vless(raw, decryption: k.vlessDecryption),
      options: const ConfigOptions(mux: MuxOptions(enabled: true)),
    ),

    // VMess
    Combination(
      'vmess raw none',
      link('vmess', uuid, 'encryption=auto&type=tcp'),
      xrayServer: vmess(raw),
      singboxServer: {
        'type': 'vmess',
        'users': [
          {'uuid': uuid},
        ],
      },
    ),
    Combination(
      'vmess ws tls',
      link('vmess', uuid, 'type=ws&path=%2Fws&{tls}'),
      xrayServer: vmess({...ws, ...xrayTls}),
    ),
    Combination(
      'vmess raw http header',
      link('vmess', uuid, 'type=tcp&headerType=http&host=a.test&path=%2F'),
      xrayServer: vmess(httpHeader),
    ),
    Combination(
      'vmess grpc tls',
      link('vmess', uuid, 'type=grpc&serviceName=svc&{tls}'),
      xrayServer: vmess({...grpc, ...xrayTls}),
    ),
    Combination(
      'vmess httpupgrade none',
      link('vmess', uuid, 'type=httpupgrade&path=%2Fup'),
      xrayServer: vmess(upgrade),
    ),
    Combination(
      'vmess kcp',
      link('vmess', uuid, 'type=kcp'),
      xrayServer: vmess(kcp),
      isUdp: true,
    ),
    Combination(
      'vmess multiplex (sing-box)',
      link('vmess', uuid, 'type=tcp&packetEncoding=xudp'),
      singboxServer: {
        'type': 'vmess',
        'users': [
          {'uuid': uuid},
        ],
        'multiplex': {'enabled': true},
      },
      options: const ConfigOptions(mux: MuxOptions(enabled: true)),
    ),

    // Trojan
    Combination(
      'trojan raw tls',
      link('trojan', 'secret', '{tls}'),
      xrayServer: trojan({...raw, ...xrayTls}),
      singboxServer: {
        'type': 'trojan',
        'users': [
          {'password': 'secret'},
        ],
        'tls': sbTls,
      },
    ),
    Combination(
      'trojan ws tls',
      link('trojan', 'secret', 'type=ws&path=%2Fws&{tls}'),
      xrayServer: trojan({...ws, ...xrayTls}),
    ),
    Combination(
      'trojan grpc reality',
      link('trojan', 'secret', 'type=grpc&serviceName=svc&$reality'),
      xrayServer: trojan({...grpc, ...xrayReality}),
    ),
    Combination(
      'trojan raw none (loopback)',
      link('trojan', 'secret', 'security=none'),
      xrayServer: trojan(raw),
    ),

    // Shadowsocks
    for (final (method, password) in const [
      ('aes-256-gcm', 'secret'),
      ('chacha20-ietf-poly1305', 'secret'),
      ('2022-blake3-aes-128-gcm', 'AAECAwQFBgcICQoLDA0ODw=='),
      (
        '2022-blake3-chacha20-poly1305',
        'AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8=',
      ),
    ])
      Combination(
        'shadowsocks $method',
        'ss://$method:${Uri.encodeComponent(password)}@127.0.0.1:{port}#test',
        xrayServer: {
          'protocol': 'shadowsocks',
          'settings': {
            'method': method,
            'password': password,
            'network': 'tcp,udp',
          },
        },
        singboxServer: {
          'type': 'shadowsocks',
          'method': method,
          'password': password,
        },
      ),
    Combination(
      'shadowsocks simple-obfs http',
      'ss://aes-256-gcm:secret@127.0.0.1:{port}'
          '?plugin=obfs-local%3Bobfs%3Dhttp%3Bobfs-host%3Da.test#test',
      xrayServer: {
        'protocol': 'shadowsocks',
        'settings': {'method': 'aes-256-gcm', 'password': 'secret'},
        'streamSettings': httpHeader,
      },
    ),
    Combination(
      'shadowsocks ws tls',
      'ss://aes-256-gcm:secret@127.0.0.1:{port}?type=ws&path=%2Fws&{tls}#test',
      xrayServer: {
        'protocol': 'shadowsocks',
        'settings': {'method': 'aes-256-gcm', 'password': 'secret'},
        'streamSettings': {...ws, ...xrayTls},
      },
    ),
    Combination(
      'shadowsocks v2ray-plugin ws',
      'ss://aes-256-gcm:secret@127.0.0.1:{port}'
          '?plugin=v2ray-plugin%3Bmux%3D0%3Bpath%3D%2Fws%3Bhost%3Da.test#test',
      xrayServer: {
        'protocol': 'shadowsocks',
        'settings': {'method': 'aes-256-gcm', 'password': 'secret'},
        'streamSettings': ws,
      },
    ),

    // Hysteria
    Combination(
      'hysteria2',
      link('hysteria2', 'secret', '{tls}'),
      xrayServer: hysteria2(),
      singboxServer: {
        'type': 'hysteria2',
        'users': [
          {'password': 'secret'},
        ],
        'tls': {
          ...sbTls,
          'alpn': ['h3'],
        },
      },
      isUdp: true,
    ),
    Combination(
      'hysteria2 salamander, bandwidth',
      link(
        'hy2',
        'secret',
        'obfs=salamander&obfs-password=obfuscate&up=50&down=100&{tls}',
      ),
      xrayServer: hysteria2(
        mask: {
          'udp': [
            {
              'type': 'salamander',
              'settings': {'password': 'obfuscate'},
            },
          ],
        },
      ),
      singboxServer: {
        'type': 'hysteria2',
        'users': [
          {'password': 'secret'},
        ],
        'obfs': {'type': 'salamander', 'password': 'obfuscate'},
        'tls': {
          ...sbTls,
          'alpn': ['h3'],
        },
      },
      isUdp: true,
    ),
    Combination(
      'hysteria2 gecko',
      link('hy2', 'secret', 'obfs=gecko&obfs-password=obfuscate&{tls}'),
      singboxServer: {
        'type': 'hysteria2',
        'users': [
          {'password': 'secret'},
        ],
        'obfs': {'type': 'gecko', 'password': 'obfuscate'},
        'tls': {
          ...sbTls,
          'alpn': ['h3'],
        },
      },
      isUdp: true,
    ),
    Combination(
      'hysteria2 port hopping, noise',
      // Nothing listens on port 9, so only hopping reaches the server.
      'hy2://secret@127.0.0.1:9?mport={port}-{port}&hop-interval=10&{tls}#t',
      singboxServer: {
        'type': 'hysteria2',
        'users': [
          {'password': 'secret'},
        ],
        'tls': {
          ...sbTls,
          'alpn': ['h3'],
        },
      },
      options: const ConfigOptions(fragment: FragmentOptions(noise: true)),
      isUdp: true,
    ),
    Combination(
      'hysteria v1',
      'hysteria://127.0.0.1:{port}?auth=secret&upmbps=50&downmbps=50'
          '&obfs=xplus&obfsParam=obfuscate&alpn=hysteria&{tls}#test',
      singboxServer: {
        'type': 'hysteria',
        'up_mbps': 100,
        'down_mbps': 100,
        'obfs': 'obfuscate',
        'users': [
          {'auth_str': 'secret'},
        ],
        'tls': {
          ...sbTls,
          'alpn': ['hysteria'],
        },
      },
      isUdp: true,
    ),
    Combination(
      'tuic',
      link(
        'tuic',
        '$uuid:secret',
        'congestion_control=bbr&udp_relay_mode=native&alpn=h3&{tls}',
      ),
      singboxServer: {
        'type': 'tuic',
        'users': [
          {'uuid': uuid, 'password': 'secret'},
        ],
        'tls': {
          ...sbTls,
          'alpn': ['h3'],
        },
      },
      isUdp: true,
    ),

    // The rest
    Combination(
      'anytls',
      link('anytls', 'secret', '{tls}'),
      singboxServer: {
        'type': 'anytls',
        'users': [
          {'password': 'secret'},
        ],
        'tls': sbTls,
      },
    ),
    Combination(
      'socks5 with password',
      'socks://dXNlcjpzZWNyZXQ@127.0.0.1:{port}#test',
      xrayServer: {
        'protocol': 'socks',
        'settings': {
          'auth': 'password',
          'users': [
            {'user': 'user', 'pass': 'secret'},
          ],
        },
      },
      singboxServer: {
        'type': 'socks',
        'users': [
          {'username': 'user', 'password': 'secret'},
        ],
      },
    ),
    Combination(
      'socks4a',
      'socks4a://127.0.0.1:{port}#test',
      singboxServer: const {'type': 'socks'},
    ),
    Combination(
      'http with password',
      'http://user:secret@127.0.0.1:{port}#test',
      xrayServer: {
        'protocol': 'http',
        'settings': {
          'users': [
            {'user': 'user', 'pass': 'secret'},
          ],
        },
      },
    ),
    Combination(
      'https with password',
      'https://user:secret@127.0.0.1:{port}?{tls}#test',
      singboxServer: {
        'type': 'http',
        'users': [
          {'username': 'user', 'password': 'secret'},
        ],
        'tls': sbTls,
      },
    ),
    Combination(
      'snell v4',
      'snell://0123456789abcdef@127.0.0.1:{port}?version=4#test',
      singboxServer: const {
        'type': 'snell',
        'version': 5,
        'psk': '0123456789abcdef',
      },
    ),
    Combination(
      'snell v6',
      'snell://0123456789abcdef@127.0.0.1:{port}?version=6#test',
      singboxServer: const {
        'type': 'snell',
        'version': 6,
        'psk': '0123456789abcdef',
      },
    ),
    Combination(
      'wireguard',
      'wireguard://${Uri.encodeComponent(k.wgClient.$1)}@127.0.0.1:{port}'
          '?publickey=${Uri.encodeComponent(k.wgServer.$2)}'
          '&address=10.9.0.2%2F32&reserved=0,0,0&mtu=1380#test',
      xrayServer: {
        'protocol': 'wireguard',
        'settings': {
          'secretKey': k.wgServer.$1,
          'address': ['10.9.0.1/24'],
          'peers': [
            {
              'publicKey': k.wgClient.$2,
              'allowedIPs': ['10.9.0.2/32'],
            },
          ],
        },
      },
      singboxServer: {
        'type': 'wireguard',
        'address': ['10.9.0.1/24'],
        'private_key': k.wgServer.$1,
        'peers': [
          {
            'public_key': k.wgClient.$2,
            'allowed_ips': ['10.9.0.2/32'],
          },
        ],
      },
      isUdp: true,
      fetchHost: '203.0.113.5',
    ),
    for (final alpn in ['h3', 'h2'])
      Combination(
        'masque $alpn',
        // user:secret
        'masque://127.0.0.1:{port}?alpn=$alpn&headers='
            '%7B%22Authorization%22%3A%22Basic%20dXNlcjpzZWNyZXQ%3D%22%7D'
            '&{tls}#test',
        xrayServer: {
          'protocol': 'masque',
          'settings': {
            'address': ['10.9.0.1/24'],
            'users': [
              {'email': 'user', 'pass': 'secret'},
            ],
          },
          'streamSettings': {
            'method': 'masque',
            'security': 'tls',
            'tlsSettings': {
              ...xrayTls['tlsSettings']! as Map<String, Object?>,
              'alpn': [alpn],
            },
          },
        },
        isUdp: alpn == 'h3',
        fetchHost: '203.0.113.5',
      ),
  ];
}
