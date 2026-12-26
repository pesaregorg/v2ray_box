import '../models/core_engine.dart';
import 'json_values.dart';
import 'proxy_profile.dart';
import 'proxy_protocol.dart';
import 'tls_settings.dart';
import 'transport_settings.dart';

/// Outbound types that are not servers.
const _notProxies = {'direct', 'block', 'dns', 'selector', 'urltest', 'bridge'};

/// Fields that only tune this client; losing them is harmless.
const _clientOnly = {
  'type',
  'tag',
  'detour',
  'domain_resolver',
  'domain_strategy',
  'multiplex',
  'network',
  'tcp_fast_open',
  'tcp_multi_path',
  'udp_fragment',
  'connect_timeout',
  'udp_over_tcp',
  'idle_session_check_interval',
  'idle_session_timeout',
  'min_idle_session',
  'heartbeat',
  'zero_rtt_handshake',
};

/// Reads a sing-box outbound or endpoint; `detour` is left to the caller.
///
/// Returns null for types that are not proxies. A proxy with something a
/// [ProxyProfile] cannot hold becomes a [ProxyProtocol.custom] profile, which
/// sing-box still runs.
ProxyProfile? parseSingboxOutbound(Map<String, dynamic> json) {
  final type = json['type'];
  if (type is! String || _notProxies.contains(type)) return null;
  final used = <String>{'server', 'server_port', 'tls', 'transport'};
  String? text(String key) {
    used.add(key);
    return switch (json[key]) {
      null => null,
      final List<dynamic> list => nullIfEmpty(list.join(',')),
      final value => nullIfEmpty('$value'),
    };
  }

  final transport = _transport(_map(json['transport']));
  final name = json['tag'] as String? ?? '';
  final custom = ProxyProfile(
    protocol: ProxyProtocol.custom,
    name: name,
    address: '${json['server'] ?? ''}',
    port: json['server_port'] as int? ?? 0,
    rawOutbound: {...json}..remove('detour'),
    rawEngine: CoreEngine.singbox,
  );
  if (transport == null) return custom;

  String? seconds(String key) =>
      RegExp(r'^(\d+)s$').firstMatch(text(key) ?? '')?.group(1);
  String? ports() => switch (json['server_ports']) {
    null => null,
    final value => () {
      used.addAll(const {'server_ports', 'hop_interval'});
      final list = value is List ? value : [value];
      return list.map((p) => '$p'.replaceFirst(':', '-')).join(',');
    }(),
  };

  ProxyProfile build(
    ProxyProtocol protocol, {
    String? username,
    String? password,
    Map<String, String?> options = const {},
    String? address,
    int? port,
  }) => ProxyProfile(
    protocol: protocol,
    name: name,
    address: address ?? '${json['server'] ?? ''}',
    port: port ?? json['server_port'] as int? ?? 0,
    username: username ?? '',
    password: password ?? '',
    transport: transport,
    tls: _tls(_map(json['tls'])),
    options: {
      for (final MapEntry(:key, :value) in options.entries) key: ?value,
    },
  );

  final obfs = _map(json['obfs']);
  final peers = json['peers'] as List? ?? const [];
  final peer = peers.length == 1
      ? _map(peers.first)
      : const <String, dynamic>{};
  final profile = switch (type) {
    'vless' => build(
      ProxyProtocol.vless,
      username: text('uuid'),
      options: {
        ProfileOption.flow: text('flow'),
        ProfileOption.packetEncoding: text('packet_encoding'),
      },
    ),
    'vmess' => build(
      ProxyProtocol.vmess,
      username: text('uuid'),
      options: {
        ProfileOption.encryption: text('security'),
        ProfileOption.alterId: text('alter_id') == '0'
            ? null
            : text('alter_id'),
        ProfileOption.packetEncoding: text('packet_encoding'),
      },
    ),
    'trojan' => build(ProxyProtocol.trojan, password: text('password')),
    'shadowsocks' => build(
      ProxyProtocol.shadowsocks,
      password: text('password'),
      options: {
        ProfileOption.method: text('method'),
        ProfileOption.plugin: text('plugin') == null
            ? null
            : [text('plugin'), text('plugin_opts')].nonNulls.join(';'),
      },
    ),
    'hysteria2' => build(
      ProxyProtocol.hysteria2,
      password: text('password'),
      options: {
        ProfileOption.obfs: text('obfs') == null ? null : '${obfs['type']}',
        ProfileOption.obfsPassword: obfs['password'] as String?,
        ProfileOption.minPacketSize: obfs['min_packet_size']?.toString(),
        ProfileOption.maxPacketSize: obfs['max_packet_size']?.toString(),
        ProfileOption.ports: ports(),
        ProfileOption.hopInterval: seconds('hop_interval'),
        ProfileOption.upMbps: text('up_mbps'),
        ProfileOption.downMbps: text('down_mbps'),
      },
    ),
    'hysteria' => build(
      ProxyProtocol.hysteria,
      password: text('auth_str'),
      options: {
        ProfileOption.obfsPassword: text('obfs'),
        ProfileOption.ports: ports(),
        ProfileOption.hopInterval: seconds('hop_interval'),
        ProfileOption.upMbps: text('up_mbps'),
        ProfileOption.downMbps: text('down_mbps'),
      },
    ),
    'tuic' => build(
      ProxyProtocol.tuic,
      username: text('uuid'),
      password: text('password'),
      options: {
        ProfileOption.congestionControl: text('congestion_control'),
        ProfileOption.udpRelayMode: text('udp_relay_mode'),
      },
    ),
    'anytls' => build(ProxyProtocol.anytls, password: text('password')),
    'socks' => build(
      ProxyProtocol.socks,
      username: text('username'),
      password: text('password'),
      options: {
        ProfileOption.version: text('version') == '5' ? null : text('version'),
      },
    ),
    'http' => build(
      ProxyProtocol.http,
      username: text('username'),
      password: text('password'),
    ),
    'ssh' => build(
      ProxyProtocol.ssh,
      username: text('user'),
      password: text('password'),
      port: json['server_port'] as int? ?? 22,
      options: {
        ProfileOption.privateKey: text('private_key'),
        ProfileOption.passphrase: text('private_key_passphrase'),
        ProfileOption.hostKey: text('host_key'),
      },
    ),
    'shadowtls' => build(
      ProxyProtocol.shadowtls,
      password: text('password'),
      options: {ProfileOption.version: text('version')},
    ),
    'wireguard' when peer['public_key'] != null => build(
      ProxyProtocol.wireguard,
      username: text('private_key'),
      address: '${peer['address'] ?? ''}',
      port: peer['port'] as int? ?? 0,
      options: {
        ProfileOption.publicKey: '${peer['public_key']}',
        ProfileOption.presharedKey: peer['pre_shared_key'] as String?,
        ProfileOption.reserved: (peer['reserved'] as List?)?.join(','),
        ProfileOption.localAddress: text('address'),
        ProfileOption.mtu: text('mtu'),
        ProfileOption.keepAlive: peer['persistent_keepalive_interval']
            ?.toString(),
      },
    ),
    // The outbound form that sing-box 1.13 removed.
    'wireguard' when json['peer_public_key'] != null => build(
      ProxyProtocol.wireguard,
      username: text('private_key'),
      options: {
        ProfileOption.publicKey: text('peer_public_key'),
        ProfileOption.presharedKey: text('pre_shared_key'),
        ProfileOption.reserved: text('reserved'),
        ProfileOption.localAddress: text('local_address'),
        ProfileOption.mtu: text('mtu'),
      },
    ),
    _ => null,
  };
  if (profile == null || profile.address.isEmpty || profile.port == 0) {
    return custom;
  }
  used.addAll(const {'peers', 'system', 'system_interface', 'interface_name'});
  final unknown = json.keys.where(
    (key) => !used.contains(key) && !_clientOnly.contains(key),
  );
  return unknown.isEmpty ? profile : custom;
}

Map<String, dynamic> _map(Object? value) =>
    value is Map ? value.cast<String, dynamic>() : const {};

String? _join(Object? value) => switch (value) {
  null => null,
  final List<dynamic> list => nullIfEmpty(list.join(',')),
  _ => nullIfEmpty('$value'),
};

TransportSettings? _transport(Map<String, dynamic> t) {
  if (t.isEmpty) return const TransportSettings();
  final type = TransportType.tryParse(t['type'] as String?);
  if (type == null) return null;
  final earlyData = t['max_early_data'] as int? ?? 0;
  final path = _join(t['path']);
  return TransportSettings(
    type: type,
    host: _join(t['host'] ?? _map(t['headers'])['Host']),
    path: earlyData > 0 ? '${path ?? '/'}?ed=$earlyData' : path,
    serviceName: _join(t['service_name']),
  );
}

TlsSettings _tls(Map<String, dynamic> t) {
  if (t['enabled'] != true) return const TlsSettings();
  final reality = _map(t['reality']);
  final ech = _map(t['ech']);
  return TlsSettings(
    security: reality['enabled'] == true
        ? TlsSecurity.reality
        : TlsSecurity.tls,
    serverName: _join(t['server_name']),
    alpn: splitList(_join(t['alpn'])),
    fingerprint: _join(_map(t['utls'])['fingerprint']),
    insecure: t['insecure'] == true,
    ech: ech['enabled'] != true
        ? null
        : _join(ech['config'])
              ?.replaceAll(RegExp('-----[A-Z ]+-----'), '')
              .replaceAll(RegExp(r'[\s,]'), ''),
    publicKey: _join(reality['public_key']),
    shortId: _join(reality['short_id']),
  );
}
