import 'dart:convert';

import '../json_values.dart';
import '../proxy_profile.dart';
import '../proxy_protocol.dart';
import '../tls_settings.dart';
import '../transport_settings.dart';
import 'base64_text.dart';
import 'link_uri.dart';

typedef _Parser = ProxyProfile Function(LinkUri uri, String link);

const Map<String, _Parser> _parsers = {
  'vless': _vless,
  'vmess': _vmess,
  'trojan': _trojan,
  'ss': _shadowsocks,
  'hysteria2': _hysteria2,
  'hy2': _hysteria2,
  'hysteria': _hysteria,
  'hy': _hysteria,
  'tuic': _tuic,
  'wireguard': _wireguard,
  'wg': _wireguard,
  'ssh': _ssh,
  'socks': _socks,
  'socks4': _socks,
  'socks4a': _socks,
  'socks5': _socks,
  'socks5h': _socks,
  'http': _http,
  'https': _http,
  'anytls': _anytls,
  'naive': _naive,
  'naive+https': _naive,
  'naive+quic': _naive,
  'snell': _snell,
  'masque': _masque,
};

/// Parses one share link; throws [FormatException] when it cannot.
ProxyProfile parseShareLink(String link) {
  final uri = LinkUri.parse(link);
  final parser = _parsers[uri.scheme];
  if (parser == null) {
    throw FormatException('Unsupported link scheme "${uri.scheme}"');
  }
  final profile = parser(uri, link.trim());
  if (profile.address.isEmpty) throw const FormatException('Missing host');
  return profile;
}

String _required(String value, String what) =>
    value.isEmpty ? throw FormatException('Missing $what') : value;

TransportSettings _transport(LinkUri uri) {
  final type = TransportType.tryParse(uri['type']);
  if (type == null) {
    throw FormatException('Unknown transport "${uri['type']}"');
  }
  return TransportSettings(
    type: type,
    host: uri['host'],
    path: uri['path'],
    headerType: uri['headerType'] == 'none' ? null : uri['headerType'],
    serviceName: uri['serviceName'],
    authority: uri['authority'],
    mode: uri['mode'],
    extra: uri['extra'],
    seed: uri['seed'],
    mtu: type == TransportType.kcp ? int.tryParse(uri['mtu'] ?? '') : null,
    tti: int.tryParse(uri['tti'] ?? ''),
    finalMask: uri['fm|finalmask'],
  );
}

TlsSettings _tls(LinkUri uri, {TlsSecurity fallback = TlsSecurity.none}) {
  final security = switch (uri['security']?.toLowerCase()) {
    null => fallback,
    'tls' || 'xtls' || '1' || 'true' => TlsSecurity.tls,
    'reality' => TlsSecurity.reality,
    _ => TlsSecurity.none,
  };
  if (security == TlsSecurity.none) return const TlsSettings();
  return TlsSettings(
    security: security,
    serverName: uri['sni|peer|servername'],
    alpn: splitList(uri['alpn']),
    fingerprint: uri['fp|fingerprint'],
    insecure: uri.flag('insecure|allowInsecure|skip-cert-verify'),
    ech: uri['ech'],
    pinnedCertSha256: uri['pcs|pinSHA256'],
    verifyNames: uri['vcn'],
    publicKey: uri['pbk'],
    shortId: uri['sid'],
    spiderX: uri['spx'],
    mldsa65Verify: uri['pqv'],
  );
}

Map<String, String> _options(Map<String, String?> values) => {
  for (final MapEntry(:key, :value) in values.entries)
    if (value != null && value.isNotEmpty) key: value,
};

ProxyProfile _vless(LinkUri uri, String link) => ProxyProfile(
  protocol: ProxyProtocol.vless,
  name: uri.name,
  address: uri.host,
  port: uri.port(),
  username: _required(uri.userInfo, 'user ID'),
  transport: _transport(uri),
  tls: _tls(uri),
  options: _options({
    ProfileOption.encryption: uri['encryption'] == 'none'
        ? null
        : uri['encryption'],
    ProfileOption.flow: uri['flow'] == 'none' ? null : uri['flow'],
    ProfileOption.packetEncoding: uri['packetEncoding'],
  }),
);

ProxyProfile _vmess(LinkUri uri, String link) {
  // The URI form always has a user part; base64 never contains '@'.
  if (uri.rawUserInfo == null) return _vmessJson(link);
  return ProxyProfile(
    protocol: ProxyProtocol.vmess,
    name: uri.name,
    address: uri.host,
    port: uri.port(),
    username: _required(uri.userInfo, 'user ID'),
    transport: _transport(uri),
    tls: _tls(uri),
    options: _options({
      ProfileOption.encryption: uri['encryption'],
      ProfileOption.alterId: uri['aid|alterId'],
      ProfileOption.packetEncoding: uri['packetEncoding'],
    }),
  );
}

ProxyProfile _vmessJson(String link) {
  final body = link.substring(link.indexOf('://') + 3).split('#').first;
  final text = tryDecodeBase64Text(LinkUri.decodeText(body));
  final Object? json;
  try {
    json = jsonDecode(text ?? '');
  } on FormatException {
    throw const FormatException('VMess link is not base64 JSON');
  }
  if (json is! Map) throw const FormatException('VMess link is not an object');
  final values = json;
  String? field(String key) => nullIfEmpty('${values[key] ?? ''}'.trim());

  final type = TransportType.tryParse(field('net'));
  if (type == null) {
    throw FormatException('Unknown transport "${field('net')}"');
  }
  final grpc = type == TransportType.grpc;
  final kcp = type == TransportType.kcp;
  final headerType = field('type') == 'none' ? null : field('type');
  final security = switch (field('tls')?.toLowerCase()) {
    'tls' || 'xtls' || '1' || 'true' => TlsSecurity.tls,
    'reality' => TlsSecurity.reality,
    _ => TlsSecurity.none,
  };
  final port = int.tryParse(field('port') ?? '') ?? 0;
  if (port < 1 || port > 65535) {
    throw const FormatException('Missing or invalid port');
  }
  return ProxyProfile(
    protocol: ProxyProtocol.vmess,
    name: field('ps') ?? '',
    address: (field('add') ?? '').replaceAll(RegExp(r'[\[\]]'), ''),
    port: port,
    username: _required(field('id') ?? '', 'user ID'),
    transport: TransportSettings(
      type: type,
      host: grpc ? null : field('host'),
      path: grpc || kcp ? null : field('path'),
      headerType: grpc || type == TransportType.xhttp ? null : headerType,
      serviceName: grpc ? field('path') : null,
      authority: grpc ? field('host') : null,
      mode: grpc || type == TransportType.xhttp ? headerType : null,
      extra: field('extra'),
      seed: kcp ? field('path') : null,
      finalMask: field('fm'),
    ),
    tls: security == TlsSecurity.none
        ? const TlsSettings()
        : TlsSettings(
            security: security,
            serverName: field('sni') ?? field('peer'),
            alpn: splitList(field('alpn')),
            fingerprint: field('fp'),
            insecure: const {
              '1',
              'true',
            }.contains(field('insecure') ?? field('allowInsecure')),
            pinnedCertSha256: field('pcs'),
            verifyNames: field('vcn'),
            publicKey: field('pbk'),
            shortId: field('sid'),
            spiderX: field('spx'),
          ),
    options: _options({
      ProfileOption.encryption: field('scy') ?? field('security'),
      ProfileOption.alterId: field('aid') == '0' ? null : field('aid'),
    }),
  );
}

ProxyProfile _trojan(LinkUri uri, String link) => ProxyProfile(
  protocol: ProxyProtocol.trojan,
  name: uri.name,
  address: uri.host,
  port: uri.port(443),
  password: _required(uri.userInfo, 'password'),
  transport: _transport(uri),
  tls: _tls(uri, fallback: TlsSecurity.tls),
);

/// `method:password` in plain or base64 form.
(String, String)? _credentials(String raw) {
  final decoded = LinkUri.decodeText(raw);
  final text = decoded.contains(':') ? decoded : tryDecodeBase64Text(decoded);
  final colon = text?.indexOf(':') ?? -1;
  return colon < 0
      ? null
      : (text!.substring(0, colon), text.substring(colon + 1));
}

ProxyProfile _shadowsocks(LinkUri uri, String link) {
  if (uri.rawUserInfo == null) {
    // Legacy form: everything before the fragment is base64.
    final body = link.substring(5).split('#').first.split('?').first;
    final text = tryDecodeBase64Text(LinkUri.decodeText(body));
    if (text == null || !text.contains('@')) {
      throw const FormatException('Invalid Shadowsocks link');
    }
    final at = text.lastIndexOf('@');
    return _shadowsocks(
      LinkUri.parse(
        'ss://${encodeBase64Url(text.substring(0, at))}'
        '${text.substring(at)}#${Uri.encodeComponent(uri.name)}',
      ),
      link,
    );
  }
  final credentials = _credentials(uri.rawUserInfo!);
  if (credentials == null || credentials.$1.isEmpty) {
    throw const FormatException('Missing Shadowsocks method or password');
  }
  return ProxyProfile(
    protocol: ProxyProtocol.shadowsocks,
    name: uri.name,
    address: uri.host,
    port: uri.port(),
    password: credentials.$2,
    transport: _transport(uri),
    tls: _tls(uri),
    options: _options({
      ProfileOption.method: credentials.$1.toLowerCase(),
      ProfileOption.plugin: uri['plugin'],
    }),
  );
}

/// The first port of a list such as `443,20000-30000`.
int _firstPort(String ports) {
  if (!RegExp(r'^\d+(-\d+)?(,\d+(-\d+)?)*$').hasMatch(ports)) {
    throw const FormatException('Invalid port list');
  }
  final values = ports.split(RegExp('[,-]')).map(int.parse);
  if (values.any((p) => p < 1 || p > 65535)) {
    throw const FormatException('Invalid port list');
  }
  return values.first;
}

ProxyProfile _hysteria2(LinkUri uri, String link) {
  final listed = uri.portText.contains(RegExp('[,-]')) ? uri.portText : null;
  final ports = listed ?? uri['mport|ports'];
  if (ports != null) _firstPort(ports);
  final obfs = uri['obfs'] == 'none' ? null : uri['obfs'];
  return ProxyProfile(
    protocol: ProxyProtocol.hysteria2,
    name: uri.name,
    address: uri.host,
    port: listed == null ? uri.port(443) : _firstPort(listed),
    password: uri.userInfo,
    transport: TransportSettings(finalMask: uri['fm']),
    tls: _tls(uri, fallback: TlsSecurity.tls),
    options: _options({
      ProfileOption.obfs: obfs,
      ProfileOption.obfsPassword: uri['obfs-password'],
      ProfileOption.minPacketSize: uri['minPacketSize'],
      ProfileOption.maxPacketSize: uri['maxPacketSize'],
      ProfileOption.ports: ports,
      ProfileOption.hopInterval: _leadingNumber(uri['hop-interval']),
      ProfileOption.upMbps: _leadingNumber(uri['up|upmbps']),
      ProfileOption.downMbps: _leadingNumber(uri['down|downmbps']),
    }),
  );
}

/// `100 Mbps` and `30s` both appear where a plain number belongs.
String? _leadingNumber(String? text) =>
    RegExp(r'^\s*(\d+)').firstMatch(text ?? '')?.group(1);

ProxyProfile _hysteria(LinkUri uri, String link) {
  final listed = uri.portText.contains(RegExp('[,-]')) ? uri.portText : null;
  final ports = listed ?? uri['mport'];
  if (ports != null) _firstPort(ports);
  final obfs = uri['obfsParam|obfs-password'] ?? uri['obfs'];
  return ProxyProfile(
    protocol: ProxyProtocol.hysteria,
    name: uri.name,
    address: uri.host,
    port: listed == null ? uri.port(443) : _firstPort(listed),
    password: uri['auth'] ?? uri.userInfo,
    tls: _tls(uri, fallback: TlsSecurity.tls),
    options: _options({
      ProfileOption.obfsPassword:
          const {'xplus', 'none', 'plain'}.contains(obfs) ? null : obfs,
      ProfileOption.ports: ports,
      ProfileOption.hopInterval: _leadingNumber(uri['hop-interval']),
      ProfileOption.upMbps: _leadingNumber(uri['upmbps|up']),
      ProfileOption.downMbps: _leadingNumber(uri['downmbps|down']),
    }),
  );
}

ProxyProfile _tuic(LinkUri uri, String link) {
  final (uuid, password) = uri.userAndPassword;
  return ProxyProfile(
    protocol: ProxyProtocol.tuic,
    name: uri.name,
    address: uri.host,
    port: uri.port(443),
    username: _required(uuid, 'user ID'),
    password: password,
    tls: _tls(uri, fallback: TlsSecurity.tls),
    options: _options({
      ProfileOption.congestionControl: uri['congestion_control|congestion'],
      ProfileOption.udpRelayMode: uri['udp_relay_mode'],
    }),
  );
}

ProxyProfile _wireguard(LinkUri uri, String link) => ProxyProfile(
  protocol: ProxyProtocol.wireguard,
  name: uri.name,
  address: uri.host,
  port: uri.port(51820),
  username: _required(uri.userInfo, 'private key'),
  transport: TransportSettings(finalMask: uri['fm|finalmask']),
  options: _options({
    ProfileOption.publicKey: _required(
      uri['publickey|pubkey|peerpublickey'] ?? '',
      'public key',
    ),
    ProfileOption.presharedKey: uri['presharedkey|psk'],
    ProfileOption.localAddress: uri['address|ip'],
    ProfileOption.reserved: uri['reserved'],
    ProfileOption.mtu: uri['mtu'],
    ProfileOption.dns: uri['dns'],
    ProfileOption.keepAlive: uri['keepalive|persistentkeepalive'],
    for (final key in amneziaKeys) key: uri[key],
  }),
);

/// AmneziaWG parameters. Neither core speaks that variant, so they are kept
/// only to say so.
const amneziaKeys = ['jc', 'jmin', 'jmax', 's1', 's2', 'h1', 'h2', 'h3', 'h4'];

ProxyProfile _ssh(LinkUri uri, String link) {
  final (user, password) = uri.userAndPassword;
  return ProxyProfile(
    protocol: ProxyProtocol.ssh,
    name: uri.name,
    address: uri.host,
    port: uri.port(22),
    username: user,
    password: password,
    options: _options({
      ProfileOption.privateKey: uri['pk'],
      ProfileOption.passphrase: uri['passphrase'],
      ProfileOption.hostKey: uri['hk'],
    }),
  );
}

ProxyProfile _socks(LinkUri uri, String link) {
  final raw = uri.rawUserInfo ?? '';
  final (user, password) = raw.contains(':')
      ? uri.userAndPassword
      : _credentials(raw) ?? (uri.userInfo, '');
  return ProxyProfile(
    protocol: ProxyProtocol.socks,
    name: uri.name,
    address: uri.host,
    port: uri.port(),
    username: user,
    password: password,
    options: _options({
      ProfileOption.version: switch (uri.scheme) {
        'socks4' => '4',
        'socks4a' => '4a',
        _ => null,
      },
    }),
  );
}

ProxyProfile _http(LinkUri uri, String link) {
  // With a path or without a port it is a web address, not a proxy.
  if (uri.portText.isEmpty || uri.path.isNotEmpty) {
    throw const FormatException('Not an HTTP proxy link');
  }
  final raw = uri.rawUserInfo ?? '';
  final (user, password) = raw.contains(':')
      ? uri.userAndPassword
      : _credentials(raw) ?? (uri.userInfo, '');
  final tls = uri.scheme == 'https' || uri['sni'] != null || uri.flag('tls');
  return ProxyProfile(
    protocol: ProxyProtocol.http,
    name: uri.name,
    address: uri.host,
    port: uri.port(),
    username: user,
    password: password,
    tls: _tls(uri, fallback: tls ? TlsSecurity.tls : TlsSecurity.none),
  );
}

ProxyProfile _anytls(LinkUri uri, String link) => ProxyProfile(
  protocol: ProxyProtocol.anytls,
  name: uri.name,
  address: uri.host,
  port: uri.port(443),
  password: _required(uri.userInfo, 'password'),
  tls: _tls(uri, fallback: TlsSecurity.tls),
);

ProxyProfile _naive(LinkUri uri, String link) {
  final (user, password) = uri.userAndPassword;
  return ProxyProfile(
    protocol: ProxyProtocol.naive,
    name: uri.name,
    address: uri.host,
    port: uri.port(443),
    username: user,
    password: password,
    tls: _tls(uri, fallback: TlsSecurity.tls),
    options: _options({
      ProfileOption.naiveTransport: uri.scheme == 'naive+quic' ? 'quic' : null,
      ProfileOption.headers: uri['extra-headers'],
    }),
  );
}

ProxyProfile _snell(LinkUri uri, String link) => ProxyProfile(
  protocol: ProxyProtocol.snell,
  name: uri.name,
  address: uri.host,
  port: uri.port(),
  password: _required(uri['psk'] ?? uri.userInfo, 'pre-shared key'),
  options: _options({
    ProfileOption.version: uri['version'],
    ProfileOption.userKey: uri['userkey'],
    ProfileOption.obfs: uri['obfs|obfs-mode'],
    ProfileOption.obfsHost: uri['obfs-host'],
    ProfileOption.mode: uri['mode'],
  }),
);

ProxyProfile _masque(LinkUri uri, String link) => ProxyProfile(
  protocol: ProxyProtocol.masque,
  name: uri.name,
  address: uri.host,
  port: uri.port(443),
  username: uri.userInfo,
  transport: TransportSettings(host: uri['host'], path: uri['path']),
  tls: _tls(uri, fallback: TlsSecurity.tls),
  options: _options({
    ProfileOption.publicKey: uri['publickey'],
    ProfileOption.localAddress: uri['address'],
    ProfileOption.dns: uri['dns'],
    ProfileOption.headers: uri['headers'],
  }),
);
