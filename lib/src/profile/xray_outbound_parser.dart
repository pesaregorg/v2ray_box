import 'dart:convert';

import '../models/core_engine.dart';
import 'json_values.dart';
import 'proxy_profile.dart';
import 'proxy_protocol.dart';
import 'tls_settings.dart';
import 'transport_settings.dart';

/// Reads an Xray outbound, in the current flat form or the older
/// `vnext` / `servers` one that Xray itself no longer accepts.
///
/// Returns null for outbounds that are not proxies. A proxy with something a
/// [ProxyProfile] cannot hold becomes a [ProxyProtocol.custom] profile.
ProxyProfile? parseXrayOutbound(Map<String, dynamic> json, {String? name}) {
  final settings = _map(json['settings']);
  final stream = _map(json['streamSettings']);
  final server = _firstMap(settings['vnext'] ?? settings['servers']);
  final user = _firstMap(server['users']);
  Object? value(String key) => settings[key] ?? server[key] ?? user[key];
  String? text(String key) => nullIfEmpty('${value(key) ?? ''}');

  final protocol = switch ('${json['protocol']}'.toLowerCase()) {
    'vless' => ProxyProtocol.vless,
    'vmess' => ProxyProtocol.vmess,
    'trojan' => ProxyProtocol.trojan,
    'shadowsocks' => ProxyProtocol.shadowsocks,
    'socks' => ProxyProtocol.socks,
    'http' => ProxyProtocol.http,
    'hysteria' => ProxyProtocol.hysteria2,
    'wireguard' => ProxyProtocol.wireguard,
    'masque' => ProxyProtocol.custom,
    _ => null,
  };
  if (protocol == null) return null;
  final title = name ?? json['tag'] as String? ?? '';
  final transport = _transport(stream);
  final isWireguard = protocol == ProxyProtocol.wireguard;
  final peer = _firstMap(settings['peers']);
  final (host, port) = isWireguard
      ? _hostPort('${peer['endpoint'] ?? ''}')
      : (text('address') ?? '', int.tryParse(text('port') ?? '') ?? 0);
  if (protocol == ProxyProtocol.custom ||
      transport == null ||
      host.isEmpty ||
      port == 0) {
    return ProxyProfile(
      protocol: ProxyProtocol.custom,
      name: title,
      address: host,
      port: port,
      rawOutbound: json,
      rawEngine: CoreEngine.xray,
    );
  }

  final mask = _map(stream['finalmask']);
  final hysteria = protocol == ProxyProtocol.hysteria2;
  return ProxyProfile(
    protocol: protocol,
    name: title,
    address: host,
    port: port,
    username: switch (protocol) {
      ProxyProtocol.wireguard => text('secretKey') ?? '',
      ProxyProtocol.vless || ProxyProtocol.vmess => text('id') ?? '',
      _ => text('user') ?? '',
    },
    password: hysteria
        ? '${_map(stream['hysteriaSettings'])['auth'] ?? ''}'
        : text('password') ?? text('pass') ?? '',
    transport: transport,
    tls: _tls(stream),
    options: {
      for (final MapEntry(:key, :value) in {
        ProfileOption.method: protocol == ProxyProtocol.shadowsocks
            ? text('method')?.toLowerCase()
            : null,
        ProfileOption.encryption: switch (protocol) {
          ProxyProtocol.vless =>
            text('encryption') == 'none' ? null : text('encryption'),
          ProxyProtocol.vmess => text('security'),
          _ => null,
        },
        ProfileOption.flow: protocol == ProxyProtocol.vless
            ? text('flow')
            : null,
        if (hysteria) ..._hysteriaOptions(mask),
        if (isWireguard) ...{
          ProfileOption.publicKey: nullIfEmpty('${peer['publicKey'] ?? ''}'),
          ProfileOption.presharedKey: nullIfEmpty(
            '${peer['preSharedKey'] ?? ''}',
          ),
          ProfileOption.keepAlive: nullIfEmpty('${peer['keepAlive'] ?? ''}'),
          ProfileOption.localAddress: _join(settings['address']),
          ProfileOption.reserved: _join(settings['reserved']),
          ProfileOption.mtu: text('mtu'),
          ProfileOption.dns: _join(settings['remoteDNS']),
        },
      }.entries)
        key: ?value,
    },
  );
}

Map<String, dynamic> _map(Object? value) =>
    value is Map ? value.cast<String, dynamic>() : const {};

Map<String, dynamic> _firstMap(Object? value) =>
    value is List && value.isNotEmpty ? _map(value.first) : const {};

String? _join(Object? value) => switch (value) {
  final List<dynamic> list => nullIfEmpty(list.join(',')),
  null => null,
  _ => nullIfEmpty('$value'),
};

(String, int) _hostPort(String endpoint) {
  final colon = endpoint.lastIndexOf(':');
  if (colon < 0) return ('', 0);
  return (
    endpoint.substring(0, colon).replaceAll(RegExp(r'[\[\]]'), ''),
    int.tryParse(endpoint.substring(colon + 1)) ?? 0,
  );
}

Map<String, String?> _hysteriaOptions(Map<String, dynamic> mask) {
  Map<String, dynamic> settingsOf(String type) => _map(
    (mask['udp'] as List? ?? const [])
        .map(_map)
        .where((m) => m['type'] == type)
        .firstOrNull?['settings'],
  );
  final obfs = settingsOf('salamander')['password'];
  final hop = settingsOf('udphop');
  return {
    ProfileOption.obfs: obfs == null ? null : 'salamander',
    ProfileOption.obfsPassword: obfs?.toString(),
    ProfileOption.ports: _join(hop['remotePorts']),
    ProfileOption.hopInterval: _join(hop['interval']),
  };
}

/// Null when the transport is one this package does not model.
TransportSettings? _transport(Map<String, dynamic> stream) {
  final method = '${stream['method'] ?? stream['network'] ?? 'raw'}';
  final type = method == 'hysteria'
      ? TransportType.tcp
      : TransportType.tryParse(method);
  if (type == null) return null;
  Map<String, dynamic> settings(String key, [String? alias]) =>
      _map(stream['${key}Settings'] ?? stream['${alias}Settings']);
  String? hostOf(Map<String, dynamic> s) => _join(
    s['host'] ?? _map(s['headers'])['Host'] ?? _map(s['headers'])['host'],
  );

  // Hysteria's masks are read into options instead.
  final mask = method == 'hysteria' ? null : stream['finalmask'];
  final finalMask = mask == null ? null : jsonEncode(mask);
  switch (type) {
    case TransportType.tcp:
      final header = _map(settings('raw', 'tcp')['header']);
      final request = _map(header['request']);
      final http = header['type'] == 'http';
      return TransportSettings(
        headerType: http ? 'http' : null,
        host: http ? _join(_map(request['headers'])['Host']) : null,
        path: http ? _join(request['path']) : null,
        finalMask: finalMask,
      );
    case TransportType.grpc:
      final s = settings('grpc');
      return TransportSettings(
        type: type,
        serviceName: _join(s['serviceName']),
        authority: _join(s['authority']),
        mode: s['multiMode'] == true ? 'multi' : null,
        finalMask: finalMask,
      );
    case TransportType.kcp:
      final s = settings('kcp');
      final header = _map(s['header'])['type'];
      return TransportSettings(
        type: type,
        headerType: header == 'none' ? null : _join(header),
        seed: _join(s['seed']),
        mtu: s['mtu'] as int?,
        tti: s['tti'] as int?,
        finalMask: finalMask,
      );
    case TransportType.xhttp:
      final s = settings('xhttp', 'splithttp');
      // Without `extra` the tuning fields sit next to host, path and mode.
      final extra =
          s['extra'] ??
          ({...s}..removeWhere(
            (key, _) => const {'host', 'path', 'mode'}.contains(key),
          ));
      return TransportSettings(
        type: type,
        host: hostOf(s),
        path: _join(s['path']),
        mode: _join(s['mode']),
        extra: extra is Map && extra.isEmpty ? null : jsonEncode(extra),
        finalMask: finalMask,
      );
    case _:
      final s = settings(type.linkName, type == TransportType.http ? 'h2' : '');
      return TransportSettings(
        type: type,
        host: hostOf(s),
        path: _join(s['path']),
        finalMask: finalMask,
      );
  }
}

TlsSettings _tls(Map<String, dynamic> stream) {
  final security = enumByName(
    TlsSecurity.values,
    stream['security'],
    TlsSecurity.none,
  );
  if (security == TlsSecurity.none) return const TlsSettings();
  final s = _map(stream['${security.name}Settings']);
  String? text(String key) => nullIfEmpty('${s[key] ?? ''}');
  return TlsSettings(
    security: security,
    serverName: text('serverName'),
    alpn: splitList(_join(s['alpn'])),
    fingerprint: text('fingerprint'),
    insecure: s['allowInsecure'] == true,
    ech: text('echConfigList'),
    pinnedCertSha256: text('pinnedPeerCertSha256'),
    verifyNames: text('verifyPeerCertByName'),
    publicKey: text('password') ?? text('publicKey'),
    shortId: text('shortId'),
    spiderX: text('spiderX'),
    mldsa65Verify: text('mldsa65Verify'),
  );
}
