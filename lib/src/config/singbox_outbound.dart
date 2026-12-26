import 'dart:convert';

import '../profile/json_values.dart';
import '../profile/proxy_profile.dart';
import '../profile/proxy_protocol.dart';
import '../profile/tls_settings.dart';
import '../profile/transport_settings.dart';
import 'config_common.dart';
import 'config_options.dart';

/// The sing-box outbounds and endpoints that carry one or more profiles.
class SingboxOutbounds {
  /// Entries for the `outbounds` list.
  final List<Map<String, dynamic>> outbounds = [];

  /// WireGuard is an endpoint, not an outbound, but shares the tag namespace.
  final List<Map<String, dynamic>> endpoints = [];

  /// Adds [p] under [tag], followed by its detours.
  void add(ProxyProfile p, String tag, ConfigOptions options) {
    final raw = p.rawOutbound;
    final main = raw == null
        ? _outbound(p, options)
        : jsonDecode(jsonEncode(raw)) as Map<String, dynamic>;
    main['tag'] = tag;
    final isEndpoint = const {
      'wireguard',
      'tailscale',
      'openconnect',
      'openvpn-client',
    }.contains(main['type']);
    (isEndpoint ? endpoints : outbounds).add(main);

    var detour = p.detour;
    final shadowTls = _shadowTls(p);
    if (shadowTls != null) detour = shadowTls.copyWith(detour: detour);
    if (detour != null) {
      final detourTag = 'detour-$tag';
      main['detour'] = detourTag;
      add(detour, detourTag, options);
    }
  }
}

Map<String, String> _pluginOptions(String plugin) => {
  for (final part in plugin.split(';').skip(1))
    if (part.contains('='))
      part.substring(0, part.indexOf('=')): part.substring(
        part.indexOf('=') + 1,
      ),
};

/// ShadowTLS travels in links as a Shadowsocks plugin, but is an outbound of
/// its own in sing-box.
ProxyProfile? _shadowTls(ProxyProfile p) {
  final plugin = p.options[ProfileOption.plugin];
  if (plugin == null || !plugin.startsWith('shadow-tls')) return null;
  final o = _pluginOptions(plugin);
  return ProxyProfile(
    protocol: ProxyProtocol.shadowtls,
    address: p.address,
    port: p.port,
    password: o['password'] ?? '',
    tls: TlsSettings(
      security: TlsSecurity.tls,
      serverName: o['host'],
      fingerprint: 'chrome',
    ),
    options: {ProfileOption.version: o['version'] ?? '3'},
  );
}

Map<String, dynamic> _outbound(ProxyProfile p, ConfigOptions options) {
  final o = p.options;
  final server = {'server': p.address, 'server_port': p.port};
  final packetEncoding = o[ProfileOption.packetEncoding];
  return withoutNulls(switch (p.protocol) {
    ProxyProtocol.vless => {
      'type': 'vless',
      ...server,
      'uuid': p.username,
      // The udp443 variant only differs in a client-side QUIC block.
      'flow': o[ProfileOption.flow] == null ? null : 'xtls-rprx-vision',
      'packet_encoding': packetEncoding,
      ..._stream(p, options),
    },
    ProxyProtocol.vmess => {
      'type': 'vmess',
      ...server,
      'uuid': p.username,
      'security': _vmessCipher(p),
      'alter_id': int.tryParse(o[ProfileOption.alterId] ?? '') ?? 0,
      'packet_encoding': packetEncoding,
      ..._stream(p, options),
    },
    ProxyProtocol.trojan => {
      'type': 'trojan',
      ...server,
      'password': p.password,
      ..._stream(p, options),
    },
    ProxyProtocol.shadowsocks => {
      'type': 'shadowsocks',
      ...server,
      'method': o[ProfileOption.method],
      'password': p.password,
      ..._ssPlugin(o[ProfileOption.plugin]),
      'multiplex': _multiplex(p, options),
    },
    ProxyProtocol.hysteria2 => {
      'type': 'hysteria2',
      ...server,
      'password': p.password,
      ..._hopping(o),
      'up_mbps': _int(o[ProfileOption.upMbps]),
      'down_mbps': _int(o[ProfileOption.downMbps]),
      if (o[ProfileOption.obfsPassword] case final obfs?)
        'obfs': withoutNulls({
          'type': o[ProfileOption.obfs] ?? 'salamander',
          'password': obfs,
          if (o[ProfileOption.obfs] == 'gecko') ...{
            'min_packet_size': _int(o[ProfileOption.minPacketSize]),
            'max_packet_size': _int(o[ProfileOption.maxPacketSize]),
          },
        }),
      'tls': _quicTls(p),
    },
    ProxyProtocol.hysteria => {
      'type': 'hysteria',
      ...server,
      'auth_str': nullIfEmpty(p.password),
      ..._hopping(o),
      // Required by the protocol; the server takes the lower of both sides.
      'up_mbps': _int(o[ProfileOption.upMbps]) ?? 100,
      'down_mbps': _int(o[ProfileOption.downMbps]) ?? 100,
      'obfs': o[ProfileOption.obfsPassword],
      'tls': _quicTls(p),
    },
    ProxyProtocol.tuic => {
      'type': 'tuic',
      ...server,
      'uuid': p.username,
      'password': p.password,
      'congestion_control': o[ProfileOption.congestionControl],
      'udp_relay_mode': o[ProfileOption.udpRelayMode],
      'tls': _quicTls(p, alpn: const ['h3']),
    },
    ProxyProtocol.wireguard => {
      'type': 'wireguard',
      'address': interfaceAddresses(o[ProfileOption.localAddress]),
      'private_key': p.username,
      'mtu': _int(o[ProfileOption.mtu]) ?? 1420,
      'peers': [
        withoutNulls({
          'address': p.address,
          'port': p.port,
          'public_key': o[ProfileOption.publicKey],
          'pre_shared_key': o[ProfileOption.presharedKey],
          'allowed_ips': ['0.0.0.0/0', '::/0'],
          'persistent_keepalive_interval': _int(o[ProfileOption.keepAlive]),
          'reserved': reservedBytes(o[ProfileOption.reserved]),
        }),
      ],
    },
    ProxyProtocol.ssh => {
      'type': 'ssh',
      ...server,
      'user': nullIfEmpty(p.username),
      'password': nullIfEmpty(p.password),
      'private_key': _privateKey(o[ProfileOption.privateKey]),
      'private_key_passphrase': o[ProfileOption.passphrase],
      'host_key': o[ProfileOption.hostKey] == null
          ? null
          : splitList(o[ProfileOption.hostKey]),
    },
    ProxyProtocol.socks => {
      'type': 'socks',
      ...server,
      'version': o[ProfileOption.version],
      ..._userPass(p),
    },
    ProxyProtocol.http => {
      'type': 'http',
      ...server,
      ..._userPass(p),
      'tls': _tls(p, options),
    },
    ProxyProtocol.anytls => {
      'type': 'anytls',
      ...server,
      'password': p.password,
      'tls': _tls(p, options),
    },
    ProxyProtocol.naive => {
      'type': 'naive',
      ...server,
      ..._userPass(p),
      'extra_headers': _headers(o[ProfileOption.headers]),
      if (o[ProfileOption.naiveTransport] == 'quic') 'quic': true,
      // Chromium does its own TLS; nearly every other field is rejected.
      'tls': withoutNulls({
        'enabled': true,
        'server_name': effectiveServerName(p),
        'ech': _ech(p.tls.ech),
      }),
    },
    ProxyProtocol.snell => {
      'type': 'snell',
      ...server,
      // v5 servers accept v4 clients; the core only names 4 and 6.
      'version': switch (_int(o[ProfileOption.version])) {
        6 => 6,
        _ => 4,
      },
      'psk': p.password,
      'userkey': o[ProfileOption.userKey],
      if (_int(o[ProfileOption.version]) == 6)
        'mode': o[ProfileOption.mode]
      else ...{
        'obfs_mode': o[ProfileOption.obfs],
        'obfs_host': o[ProfileOption.obfsHost],
      },
    },
    ProxyProtocol.shadowtls => {
      'type': 'shadowtls',
      ...server,
      'version': _int(o[ProfileOption.version]) ?? 3,
      'password': nullIfEmpty(p.password),
      'tls': _tls(p, options),
    },
    ProxyProtocol.masque || ProxyProtocol.custom => throw StateError(
      '${p.protocol.name} does not run on sing-box',
    ),
  });
}

/// sing-box turns `auto` into the `zero` cipher inside TLS, which current Xray
/// servers reject.
String _vmessCipher(ProxyProfile p) {
  final cipher = p.options[ProfileOption.encryption] ?? 'auto';
  return cipher == 'auto' && p.tls.enabled ? 'aes-128-gcm' : cipher;
}

int? _int(String? text) => int.tryParse(text ?? '');

Map<String, dynamic> _userPass(ProxyProfile p) => p.username.isEmpty
    ? const {}
    : {'username': p.username, 'password': p.password};

/// `20000-30000,40000` becomes `20000:30000` and `40000:40000`.
Map<String, dynamic> _hopping(Map<String, String> o) {
  if (o[ProfileOption.ports] == null) return const {};
  final interval = _int(o[ProfileOption.hopInterval]) ?? 30;
  return {
    'server_ports': [
      for (final range in splitList(o[ProfileOption.ports]))
        range.contains('-') ? range.replaceFirst('-', ':') : '$range:$range',
    ],
    'hop_interval': '${interval < 5 ? 5 : interval}s',
  };
}

Map<String, dynamic> _ssPlugin(String? plugin) {
  if (plugin == null || plugin.startsWith('shadow-tls')) return const {};
  final end = plugin.indexOf(';');
  final name = end < 0 ? plugin : plugin.substring(0, end);
  return {
    'plugin': name == 'simple-obfs' ? 'obfs-local' : name,
    if (end >= 0) 'plugin_opts': plugin.substring(end + 1),
  };
}

/// Accepts a whole key file or just its base64 body.
String? _privateKey(String? key) {
  if (key == null) return null;
  if (key.contains('-----BEGIN')) return '${key.trim()}\n';
  return '-----BEGIN OPENSSH PRIVATE KEY-----\n${key.trim()}\n'
      '-----END OPENSSH PRIVATE KEY-----\n';
}

Map<String, String>? _headers(String? text) => text == null
    ? null
    : {
        for (final line in const LineSplitter().convert(text))
          if (line.contains(':'))
            line.substring(0, line.indexOf(':')).trim(): line
                .substring(line.indexOf(':') + 1)
                .trim(),
      };

Map<String, dynamic> _stream(ProxyProfile p, ConfigOptions options) => {
  'tls': _tls(p, options),
  'transport': _transport(p.transport),
  'multiplex': _multiplex(p, options),
};

Map<String, dynamic>? _multiplex(ProxyProfile p, ConfigOptions options) =>
    !options.mux.enabled || p.options.containsKey(ProfileOption.flow)
    ? null
    : {
        'enabled': true,
        'protocol': options.mux.protocol,
        'max_streams': options.mux.maxStreams,
        'padding': options.mux.padding,
      };

Map<String, dynamic>? _transport(TransportSettings t) {
  final headers = t.host == null ? null : {'Host': splitList(t.host).first};
  switch (t.type) {
    // sing-box folds V2Ray's TCP HTTP header into its HTTP transport.
    case TransportType.tcp when t.headerType == 'http':
      return withoutNulls({
        'type': 'http',
        'host': t.host == null ? null : splitList(t.host),
        'path': splitList(t.path ?? '/').first,
        'method': 'GET',
      });
    case TransportType.http:
      return withoutNulls({
        'type': 'http',
        'host': t.host == null ? null : splitList(t.host),
        'path': t.path ?? '/',
      });
    case TransportType.ws:
      final (path, earlyData) = splitEarlyData(t.path);
      return withoutNulls({
        'type': 'ws',
        'path': path,
        'headers': headers,
        'max_early_data': earlyData,
        if (earlyData != null)
          'early_data_header_name': 'Sec-WebSocket-Protocol',
      });
    case TransportType.httpUpgrade:
      return withoutNulls({
        'type': 'httpupgrade',
        'host': t.host,
        'path': splitEarlyData(t.path).$1,
      });
    case TransportType.grpc:
      return {'type': 'grpc', 'service_name': t.serviceName ?? ''};
    case TransportType.quic:
      return {'type': 'quic'};
    case _:
      return null;
  }
}

const _fingerprints = {
  'chrome',
  'firefox',
  'edge',
  'safari',
  '360',
  'qq',
  'ios',
  'android',
  'random',
  'randomized',
};

Map<String, dynamic>? _tls(ProxyProfile p, ConfigOptions options) {
  final tls = p.tls;
  if (!tls.enabled) return null;
  final type = p.transport.type;
  final reality = tls.security == TlsSecurity.reality;
  // Fingerprints Xray knows and sing-box does not are Chrome variants.
  final fingerprint = tls.fingerprint == null
      ? (reality ? 'chrome' : null)
      : _fingerprints.contains(tls.fingerprint)
      ? tls.fingerprint
      : 'chrome';
  // The core ignores fragment under REALITY.
  final fragment =
      options.fragment.enabled && !reality && type != TransportType.quic;
  return withoutNulls({
    'enabled': true,
    'server_name': effectiveServerName(p),
    'insecure': tls.insecure ? true : null,
    'alpn': type == TransportType.ws || type == TransportType.httpUpgrade
        // An HTTP/2 answer would break the upgrade.
        ? ['http/1.1']
        : (tls.alpn.isEmpty ? null : tls.alpn),
    'utls': fingerprint == null || type == TransportType.quic
        ? null
        : {'enabled': true, 'fingerprint': fingerprint},
    'ech': _ech(tls.ech),
    if (reality)
      'reality': withoutNulls({
        'enabled': true,
        'public_key': tls.publicKey,
        'short_id': tls.shortId,
      }),
    'fragment': fragment ? true : null,
  });
}

/// TLS inside QUIC: no uTLS and no fragments.
Map<String, dynamic> _quicTls(ProxyProfile p, {List<String>? alpn}) =>
    withoutNulls({
      'enabled': true,
      'server_name': effectiveServerName(p),
      'insecure': p.tls.insecure ? true : null,
      'alpn': p.tls.alpn.isEmpty ? alpn : p.tls.alpn,
      'ech': _ech(p.tls.ech),
    });

Map<String, dynamic>? _ech(String? ech) {
  if (ech == null) return null;
  if (!ech.contains('://')) {
    return {
      'enabled': true,
      'config': [
        '-----BEGIN ECH CONFIGS-----',
        ech.replaceAll(' ', '+'),
        '-----END ECH CONFIGS-----',
      ],
    };
  }
  // `name+https://resolver`: the core looks the key up with its own DNS.
  final name = ech.contains('+') ? ech.substring(0, ech.indexOf('+')) : '';
  return {'enabled': true, if (name.isNotEmpty) 'query_server_name': name};
}
