import 'dart:convert';

import '../json_values.dart';
import '../proxy_profile.dart';
import '../proxy_protocol.dart';
import '../tls_settings.dart';
import '../transport_settings.dart';
import 'base64_text.dart';

/// The share link of [p]; throws [UnsupportedError] when its protocol has none.
String encodeShareLink(ProxyProfile p) {
  final o = p.options;
  final user = Uri.encodeComponent(p.username);
  final password = Uri.encodeComponent(p.password);
  String? both() => p.username.isEmpty && p.password.isEmpty
      ? null
      : p.password.isEmpty
      ? user
      : '$user:$password';

  return switch (p.protocol) {
    ProxyProtocol.vless => _link(p, 'vless', user, {
      'encryption': o[ProfileOption.encryption] ?? 'none',
      'flow': o[ProfileOption.flow],
      'packetEncoding': o[ProfileOption.packetEncoding],
      ..._stream(p),
    }),
    ProxyProtocol.vmess => _vmess(p),
    ProxyProtocol.trojan => _link(p, 'trojan', password, _stream(p)),
    ProxyProtocol.shadowsocks => _shadowsocks(p),
    ProxyProtocol.hysteria2 => _link(p, 'hysteria2', nullIfEmpty(password), {
      ..._tls(p, implied: TlsSecurity.tls),
      'pcs': null,
      'pinSHA256': p.tls.pinnedCertSha256,
      ..._own(p),
      'fm': p.transport.finalMask,
    }),
    ProxyProtocol.hysteria => _link(p, 'hysteria', null, {
      'auth': nullIfEmpty(p.password),
      ..._tls(p, implied: TlsSecurity.tls),
      'sni': null,
      'peer': p.tls.serverName,
      'upmbps': o[ProfileOption.upMbps],
      'downmbps': o[ProfileOption.downMbps],
      if (o[ProfileOption.obfsPassword] case final obfs?) ...{
        'obfs': 'xplus',
        'obfsParam': obfs,
      },
      'mport': o[ProfileOption.ports],
      'hop-interval': o[ProfileOption.hopInterval],
    }),
    ProxyProtocol.tuic => _link(p, 'tuic', '$user:$password', {
      ..._tls(p, implied: TlsSecurity.tls),
      ..._own(p),
    }),
    ProxyProtocol.wireguard => _link(p, 'wireguard', user, {
      ..._own(p),
      'fm': p.transport.finalMask,
    }),
    ProxyProtocol.ssh => _link(p, 'ssh', both(), _own(p)),
    ProxyProtocol.socks => _link(
      p,
      switch (o[ProfileOption.version]) {
        '4' => 'socks4',
        '4a' => 'socks4a',
        _ => 'socks',
      },
      p.username.isEmpty && p.password.isEmpty
          ? null
          : encodeBase64Url('${p.username}:${p.password}'),
      const {},
    ),
    ProxyProtocol.http => _link(
      p,
      p.tls.enabled ? 'https' : 'http',
      both(),
      p.tls.enabled ? _tls(p, implied: TlsSecurity.tls) : const {},
    ),
    ProxyProtocol.anytls => _link(
      p,
      'anytls',
      password,
      _tls(p, implied: TlsSecurity.tls),
    ),
    ProxyProtocol.naive => _link(
      p,
      o[ProfileOption.naiveTransport] == 'quic' ? 'naive+quic' : 'naive+https',
      both(),
      {
        ..._tls(p, implied: TlsSecurity.tls),
        'extra-headers': o[ProfileOption.headers],
      },
    ),
    ProxyProtocol.snell => _link(p, 'snell', password, _own(p)),
    ProxyProtocol.masque => _link(p, 'masque', user, {
      ..._tls(p, implied: TlsSecurity.tls),
      'host': p.transport.host,
      'path': p.transport.path,
      'publickey': o[ProfileOption.publicKey],
      'address': o[ProfileOption.localAddress],
      'dns': o[ProfileOption.dns],
      'headers': o[ProfileOption.headers],
    }),
    ProxyProtocol.shadowtls || ProxyProtocol.custom => throw UnsupportedError(
      '${p.protocol.displayName} has no share-link format',
    ),
  };
}

Map<String, String?> _own(ProxyProfile p) => p.options;

String _link(
  ProxyProfile p,
  String scheme,
  String? userInfo,
  Map<String, String?> query,
) {
  final host = p.address.contains(':') ? '[${p.address}]' : p.address;
  final parameters = [
    for (final MapEntry(:key, :value) in query.entries)
      if (value != null && value.isNotEmpty)
        '$key=${Uri.encodeComponent(value)}',
  ];
  return [
    '$scheme://',
    if (userInfo != null) '$userInfo@',
    '$host:${p.port}',
    if (parameters.isNotEmpty) '?${parameters.join('&')}',
    if (p.name.isNotEmpty) '#${Uri.encodeComponent(p.name)}',
  ].join();
}

/// TLS parameters; `security` is left out when it equals [implied].
Map<String, String?> _tls(ProxyProfile p, {TlsSecurity? implied}) {
  final tls = p.tls;
  return {
    'security': tls.security == implied ? null : tls.security.name,
    if (tls.enabled) ...{
      'sni': tls.serverName,
      'alpn': tls.alpn.join(','),
      'fp': tls.fingerprint,
      'ech': tls.ech,
      'pcs': tls.pinnedCertSha256,
      'vcn': tls.verifyNames,
      'pbk': tls.publicKey,
      'sid': tls.shortId,
      'spx': tls.spiderX,
      'pqv': tls.mldsa65Verify,
      if (tls.insecure) ...{'insecure': '1', 'allowInsecure': '1'},
    },
  };
}

Map<String, String?> _stream(ProxyProfile p) {
  final t = p.transport;
  return {
    'type': t.type.linkName,
    'headerType': t.headerType,
    'host': t.host,
    'path': t.path,
    'serviceName': t.serviceName,
    'authority': t.authority,
    'mode': t.mode,
    'extra': t.extra,
    'seed': t.seed,
    'mtu': t.mtu?.toString(),
    'tti': t.tti?.toString(),
    'fm': t.finalMask,
    ..._tls(p),
  };
}

String _vmess(ProxyProfile p) {
  final t = p.transport;
  final tls = p.tls;
  // The base64 form has no field for these; the URI form does.
  if (tls.ech != null ||
      tls.mldsa65Verify != null ||
      t.mtu != null ||
      t.tti != null ||
      p.options.containsKey(ProfileOption.packetEncoding)) {
    return _link(p, 'vmess', Uri.encodeComponent(p.username), {
      'encryption': p.options[ProfileOption.encryption],
      'aid': p.options[ProfileOption.alterId],
      'packetEncoding': p.options[ProfileOption.packetEncoding],
      ..._stream(p),
    });
  }
  final json = withoutNulls({
    'v': '2',
    'ps': p.name,
    'add': p.address,
    'port': '${p.port}',
    'id': p.username,
    'aid': p.options[ProfileOption.alterId] ?? '0',
    'scy': p.options[ProfileOption.encryption] ?? 'auto',
    'net': t.type.linkName,
    'type': t.mode ?? t.headerType ?? 'none',
    'host': t.authority ?? t.host ?? '',
    'path': t.serviceName ?? t.seed ?? t.path ?? '',
    'extra': t.extra,
    'fm': t.finalMask,
    'tls': tls.enabled ? tls.security.name : '',
    'sni': tls.serverName ?? '',
    'alpn': tls.alpn.join(','),
    'fp': tls.fingerprint ?? '',
    'insecure': tls.insecure ? '1' : null,
    'pcs': tls.pinnedCertSha256,
    'vcn': tls.verifyNames,
    'pbk': tls.publicKey,
    'sid': tls.shortId,
    'spx': tls.spiderX,
  });
  return 'vmess://${base64.encode(utf8.encode(jsonEncode(json)))}';
}

String _shadowsocks(ProxyProfile p) {
  final method = p.options[ProfileOption.method] ?? '';
  // SIP002: 2022 ciphers use percent-encoding, the older ones base64url.
  final userInfo = method.startsWith('2022-')
      ? '$method:${Uri.encodeComponent(p.password)}'
      : encodeBase64Url('$method:${p.password}');
  final plain = p.transport.type == TransportType.tcp && !p.tls.enabled;
  return _link(p, 'ss', userInfo, {
    'plugin': p.options[ProfileOption.plugin],
    if (!plain || p.transport.headerType != null) ..._stream(p),
  });
}
