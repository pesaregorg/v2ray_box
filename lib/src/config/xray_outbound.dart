import 'dart:convert';

import '../profile/core_support.dart' show isSimpleObfsHttp;
import '../profile/json_values.dart';
import '../profile/proxy_profile.dart';
import '../profile/proxy_protocol.dart';
import '../profile/tls_settings.dart';
import '../profile/transport_settings.dart';
import 'config_common.dart';
import 'config_options.dart';

/// Xray `sockopt.domainStrategy` for [mode].
String xrayDomainStrategy(Ipv6Mode mode) => switch (mode) {
  Ipv6Mode.disable => 'UseIPv4',
  Ipv6Mode.preferIpv4 => 'UseIPv4v6',
  Ipv6Mode.preferIpv6 => 'UseIPv6v4',
  Ipv6Mode.only => 'UseIPv6',
};

/// The outbounds that carry [p]: the one called [tag] first, then its detours.
///
/// With [resolveServer] the core's own DNS resolves the server's name; without
/// it (auxiliary instances) the name goes to the system resolver.
List<Map<String, dynamic>> buildXrayOutbounds(
  ProxyProfile p,
  String tag,
  ConfigOptions options, {
  bool resolveServer = true,
}) {
  final detourTag = p.detour == null ? null : 'detour-$tag';
  final outbound = <String, dynamic>{
    ...p.rawOutbound == null ? _outbound(p, options) : _copy(p.rawOutbound!),
    'tag': tag,
  };
  final sockopt = withoutNulls({
    'dialerProxy': detourTag,
    if (resolveServer && detourTag == null && !isIp(p.address))
      'domainStrategy': xrayDomainStrategy(options.ipv6Mode),
  });
  if (sockopt.isNotEmpty) {
    final stream = outbound['streamSettings'] as Map<String, dynamic>?;
    outbound['streamSettings'] = {
      ...?stream,
      'sockopt': {
        ...?(stream?['sockopt'] as Map<String, dynamic>?),
        ...sockopt,
      },
    };
  }
  return [
    outbound,
    if (p.detour != null)
      ...buildXrayOutbounds(
        p.detour!,
        detourTag!,
        options,
        resolveServer: resolveServer,
      ),
  ];
}

Map<String, dynamic> _copy(Map<String, dynamic> json) =>
    jsonDecode(jsonEncode(json)) as Map<String, dynamic>;

Map<String, dynamic> _outbound(ProxyProfile p, ConfigOptions options) {
  final o = p.options;
  final server = {'address': p.address, 'port': p.port};
  return switch (p.protocol) {
    ProxyProtocol.vless => {
      'protocol': 'vless',
      'settings': withoutNulls({
        ...server,
        'id': p.username,
        'encryption': o[ProfileOption.encryption] ?? 'none',
        'flow': o[ProfileOption.flow],
        'multiplex': _multiplex(p, options),
      }),
      'streamSettings': _stream(p, options),
    },
    ProxyProtocol.vmess => {
      'protocol': 'vmess',
      'settings': withoutNulls({
        ...server,
        'id': p.username,
        'security': o[ProfileOption.encryption] ?? 'auto',
        'multiplex': _multiplex(p, options),
      }),
      'streamSettings': _stream(p, options),
    },
    ProxyProtocol.trojan => {
      'protocol': 'trojan',
      'settings': {...server, 'password': p.password},
      'streamSettings': _stream(p, options),
    },
    ProxyProtocol.shadowsocks => {
      'protocol': 'shadowsocks',
      'settings': {
        ...server,
        'method': o[ProfileOption.method],
        'password': p.password,
      },
      'streamSettings': _stream(_withObfsHttp(p), options),
    },
    ProxyProtocol.socks => {
      'protocol': 'socks',
      'settings': {..._userPass(p), ...server},
    },
    ProxyProtocol.http => {
      'protocol': 'http',
      'settings': {..._userPass(p), ...server},
      if (p.tls.enabled) 'streamSettings': _stream(p, options),
    },
    ProxyProtocol.hysteria2 => {
      'protocol': 'hysteria',
      'settings': {'version': 2, ...server},
      'streamSettings': _hysteriaStream(p, options),
    },
    ProxyProtocol.wireguard => {
      'protocol': 'wireguard',
      'settings': withoutNulls({
        'secretKey': p.username,
        'address': interfaceAddresses(o[ProfileOption.localAddress]),
        'peers': [
          withoutNulls({
            'publicKey': o[ProfileOption.publicKey],
            'preSharedKey': o[ProfileOption.presharedKey],
            'endpoint':
                '${p.address.contains(':') ? '[${p.address}]' : p.address}'
                ':${p.port}',
            'keepAlive': int.tryParse(o[ProfileOption.keepAlive] ?? ''),
          }),
        ],
        'mtu': int.tryParse(o[ProfileOption.mtu] ?? '') ?? 1420,
        'reserved': reservedBytes(o[ProfileOption.reserved]),
        'remoteDNS': _dnsIps(p),
        // The kernel device needs root and would change system routes.
        'noKernelTun': true,
      }),
      if (_finalMask(p, options) case final mask?)
        'streamSettings': {'finalmask': mask},
    },
    ProxyProtocol.masque => {
      'protocol': 'masque',
      'settings': withoutNulls({...server, 'remoteDNS': _dnsIps(p)}),
      'streamSettings': _masqueStream(p),
    },
    _ => throw StateError('${p.protocol.name} does not run on Xray'),
  };
}

Map<String, dynamic> _userPass(ProxyProfile p) =>
    p.username.isEmpty ? const {} : {'user': p.username, 'pass': p.password};

List<String>? _dnsIps(ProxyProfile p) {
  final ips = splitList(p.options[ProfileOption.dns]).where(isIp).toList();
  return ips.isEmpty ? null : ips;
}

/// simple-obfs in HTTP mode looks like the raw transport's HTTP header.
ProxyProfile _withObfsHttp(ProxyProfile p) {
  final plugin = p.options[ProfileOption.plugin];
  if (plugin == null || !isSimpleObfsHttp(plugin)) return p;
  final values = {
    for (final part in plugin.split(';'))
      if (part.contains('='))
        part.split('=').first: part.substring(part.indexOf('=') + 1),
  };
  return p.copyWith(
    transport: TransportSettings(
      headerType: 'http',
      host: values['obfs-host'],
      path: values['path'],
    ),
  );
}

/// Xray's Mux.Cool, only on VLESS and VMess. Vision owns the TCP stream, so
/// there only UDP is multiplexed.
Map<String, dynamic>? _multiplex(ProxyProfile p, ConfigOptions options) {
  if (!options.mux.enabled || p.transport.type == TransportType.xhttp) {
    return null;
  }
  return {
    if (!p.options.containsKey(ProfileOption.flow))
      'maxInnerConns': options.mux.maxStreams,
    'xudpMaxInnerConns': 16,
  };
}

Map<String, dynamic> _stream(ProxyProfile p, ConfigOptions options) {
  final t = p.transport;
  final path = t.path ?? '/';
  return withoutNulls({
    'method': switch (t.type) {
      TransportType.tcp => 'raw',
      _ => t.type.linkName,
    },
    ...switch (t.type) {
      TransportType.tcp when t.headerType == 'http' => {
        'rawSettings': {
          'header': {
            'type': 'http',
            'request': {
              'version': '1.1',
              'method': 'GET',
              'path': splitList(path),
              'headers': {
                if (t.host != null) 'Host': splitList(t.host),
                'Accept-Encoding': ['gzip, deflate'],
                'Connection': ['keep-alive'],
                'Pragma': 'no-cache',
              },
            },
          },
        },
      },
      TransportType.ws => {
        'wsSettings': withoutNulls({'host': t.host, 'path': path}),
      },
      TransportType.httpUpgrade => {
        'httpupgradeSettings': withoutNulls({'host': t.host, 'path': path}),
      },
      TransportType.grpc => {
        'grpcSettings': withoutNulls({
          'serviceName': t.serviceName ?? '',
          'authority': t.authority,
          'multiMode': t.mode == 'multi',
        }),
      },
      TransportType.xhttp => {
        'xhttpSettings': withoutNulls({
          'host': t.host,
          'path': path,
          'mode': t.mode ?? 'auto',
          'extra': t.extra == null ? null : _tryJson(t.extra!),
        }),
      },
      TransportType.kcp => {
        'kcpSettings': withoutNulls({'mtu': t.mtu, 'tti': t.tti}),
      },
      _ => const <String, dynamic>{},
    },
    ..._security(p),
    'finalmask': _finalMask(p, options),
  });
}

Object? _tryJson(String text) {
  try {
    return jsonDecode(text);
  } on FormatException {
    return null;
  }
}

Map<String, dynamic> _security(ProxyProfile p, {List<String>? alpn}) {
  final tls = p.tls;
  return switch (tls.security) {
    TlsSecurity.none => const {},
    TlsSecurity.tls => {
      'security': 'tls',
      'tlsSettings': withoutNulls({
        'serverName': effectiveServerName(p),
        'alpn': alpn ?? (tls.alpn.isEmpty ? null : tls.alpn),
        'fingerprint': tls.fingerprint,
        'echConfigList': tls.ech,
        'pinnedPeerCertSha256': tls.pinnedCertSha256,
        'verifyPeerCertByName': tls.verifyNames,
      }),
    },
    TlsSecurity.reality => {
      'security': 'reality',
      'realitySettings': withoutNulls({
        'serverName': effectiveServerName(p),
        'fingerprint': tls.fingerprint ?? 'chrome',
        'password': tls.publicKey,
        'shortId': tls.shortId ?? '',
        'spiderX': tls.spiderX,
        'mldsa65Verify': tls.mldsa65Verify,
      }),
    },
  };
}

Map<String, dynamic> _hysteriaStream(ProxyProfile p, ConfigOptions options) => {
  'method': 'hysteria',
  'hysteriaSettings': {'version': 2, 'auth': p.password},
  ..._security(p, alpn: const ['h3']),
  'finalmask': ?_finalMask(p, options),
};

Map<String, dynamic> _masqueStream(ProxyProfile p) {
  final o = p.options;
  final alpn = p.tls.alpn.contains('h2') ? 'h2' : 'h3';
  return {
    'method': 'masque',
    'masqueSettings': withoutNulls({
      'host': p.transport.host,
      'path': p.transport.path,
      'headers': o[ProfileOption.headers] == null
          ? null
          : _tryJson(o[ProfileOption.headers]!),
      if (p.username.isNotEmpty)
        'warp': {
          'privateKey': p.username,
          'publicKey': o[ProfileOption.publicKey] ?? '',
          'address': interfaceAddresses(o[ProfileOption.localAddress]),
        },
    }),
    ..._security(p, alpn: [alpn]),
  };
}

/// Packet shaping. A profile's own `fm` wins over everything generated.
Map<String, dynamic>? _finalMask(ProxyProfile p, ConfigOptions options) {
  if (p.transport.finalMask case final own?) {
    if (_tryJson(own) case final Map<String, dynamic> mask) return mask;
  }
  final f = options.fragment;
  final o = p.options;
  final hysteria = p.protocol == ProxyProtocol.hysteria2;
  final kcp = p.transport.type == TransportType.kcp;
  final overUdp = hysteria || kcp || p.protocol == ProxyProtocol.wireguard;

  final tcp = [
    if (f.enabled && p.tls.enabled && !overUdp)
      {
        'type': 'fragment',
        'settings': {
          // REALITY's ClientHello is not recognised as one.
          'packets':
              p.tls.security == TlsSecurity.reality && f.packets == 'tlshello'
              ? '1-3'
              : f.packets,
          'length': f.length,
          'delay': f.delay,
        },
      },
  ];
  final udp = [
    if (f.noise && overUdp)
      {
        'type': 'noise',
        'settings': {
          'noise': [
            {'rand': f.noiseLength, 'delay': f.noiseDelay},
          ],
        },
      },
    if (kcp) ..._kcpMasks(p.transport),
    if (hysteria && o[ProfileOption.obfsPassword] != null)
      {
        'type': 'salamander',
        'settings': {
          'password': o[ProfileOption.obfsPassword],
          if (o[ProfileOption.obfs] == 'gecko')
            'packetSize':
                '${o[ProfileOption.minPacketSize] ?? 512}-'
                '${o[ProfileOption.maxPacketSize] ?? 1200}',
        },
      },
    // Hopping replaces the socket itself, so it has to come last.
    if (hysteria && o[ProfileOption.ports] != null)
      {
        'type': 'udphop',
        'settings': {
          'mode': 'intervalLocal,intervalRemote',
          'interval': _hopInterval(o[ProfileOption.hopInterval]),
          'remotePorts': o[ProfileOption.ports],
        },
      },
  ];
  final up = o[ProfileOption.upMbps];
  final down = o[ProfileOption.downMbps];
  final mask = {
    if (tcp.isNotEmpty) 'tcp': tcp,
    if (udp.isNotEmpty) 'udp': udp,
    if (hysteria && (up != null || down != null))
      'quicParams': {
        'congestion': 'brutal',
        if (up != null) 'brutalUp': '$up mbps',
        if (down != null) 'brutalDown': '$down mbps',
      },
  };
  return mask.isEmpty ? null : mask;
}

int _hopInterval(String? text) {
  final seconds = int.tryParse(text ?? '') ?? 30;
  return seconds < 5 ? 5 : seconds;
}

/// The packet format of mKCP before Xray split it out of the transport.
List<Map<String, dynamic>> _kcpMasks(TransportSettings t) {
  final header = t.headerType == 'wechat-video' ? 'wechat' : t.headerType;
  return [
    {
      'type': 'mkcp-legacy',
      if (t.seed != null) 'settings': {'value': t.seed},
    },
    if (header != null)
      {
        'type': 'mkcp-legacy',
        'settings': withoutNulls({
          'header': header,
          'value': header == 'dns' ? t.host : null,
        }),
      },
  ];
}
