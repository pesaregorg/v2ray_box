import 'dart:convert';

import '../models/core_engine.dart';
import 'core_support.dart';
import '../subscription/profile_list_parser.dart';
import 'json_values.dart';
import 'link/share_link_encoder.dart';
import 'link/share_link_parser.dart';
import 'proxy_protocol.dart';
import 'tls_settings.dart';
import 'transport_settings.dart';

/// One proxy server, independent of the core that will run it.
///
/// Create it from a share link with [ProxyProfile.parse], or directly.
class ProxyProfile {
  /// Creates a profile from its parts.
  const ProxyProfile({
    required this.protocol,
    required this.address,
    required this.port,
    this.name = '',
    this.username = '',
    this.password = '',
    this.transport = const TransportSettings(),
    this.tls = const TlsSettings(),
    this.options = const {},
    this.detour,
    this.rawOutbound,
    this.rawEngine,
  });

  /// Proxy protocol.
  final ProxyProtocol protocol;

  /// Display name; the fragment of the share link.
  final String name;

  /// Server host name or IP address (IPv6 without brackets).
  final String address;

  /// Server port.
  final int port;

  /// UUID for VLESS, VMess and TUIC; user name for SOCKS, HTTP, SSH and Naive;
  /// private key for WireGuard and MASQUE; empty for the rest.
  final String username;

  /// Password, auth string or pre-shared key of the protocol.
  final String password;

  /// Transport layer.
  final TransportSettings transport;

  /// Security layer.
  final TlsSettings tls;

  /// Protocol-specific values; see [ProfileOption] for the keys.
  final Map<String, String> options;

  /// Reach this server through another one (a proxy chain). Share links cannot
  /// carry it; [toJson] does.
  final ProxyProfile? detour;

  /// [ProxyProtocol.custom] only: the core's own outbound object.
  final Map<String, dynamic>? rawOutbound;

  /// [ProxyProtocol.custom] only: the core that understands [rawOutbound].
  final CoreEngine? rawEngine;

  /// Parses a share link. Throws [FormatException] when it is not one, or when
  /// it lacks something the protocol cannot work without.
  factory ProxyProfile.parse(String link) => parseShareLink(link);

  /// Like [ProxyProfile.parse], but returns null instead of throwing.
  static ProxyProfile? tryParse(String link) {
    try {
      return parseShareLink(link);
    } on FormatException {
      return null;
    }
  }

  /// Parses any subscription body: share links (plain or base64), sing-box JSON
  /// or Xray JSON. Entries that cannot be understood are skipped.
  static List<ProxyProfile> parseAll(String text) => parseProfiles(text);

  /// The share link of this profile. Throws [UnsupportedError] for
  /// [ProxyProtocol.custom] and [ProxyProtocol.shadowtls], which have none.
  /// [detour] is not part of any link format and is left out.
  String toLink() => encodeShareLink(this);

  /// Whether [engine] can run this profile; see [unsupportedReason].
  bool supports(CoreEngine engine) => unsupportedReason(engine) == null;

  /// Why [engine] cannot run this profile, or null when it can.
  String? unsupportedReason(CoreEngine engine) =>
      profileUnsupportedReason(this, engine);

  /// A copy with some fields replaced.
  ///
  /// A null argument keeps the current value, so this cannot remove a
  /// [detour]; create the profile again for that.
  ProxyProfile copyWith({
    String? name,
    String? address,
    int? port,
    String? username,
    String? password,
    TransportSettings? transport,
    TlsSettings? tls,
    Map<String, String>? options,
    ProxyProfile? detour,
  }) => ProxyProfile(
    protocol: protocol,
    name: name ?? this.name,
    address: address ?? this.address,
    port: port ?? this.port,
    username: username ?? this.username,
    password: password ?? this.password,
    transport: transport ?? this.transport,
    tls: tls ?? this.tls,
    options: options ?? this.options,
    detour: detour ?? this.detour,
    rawOutbound: rawOutbound,
    rawEngine: rawEngine,
  );

  /// Restores a profile written by [toJson].
  factory ProxyProfile.fromJson(Map<String, dynamic> json) => ProxyProfile(
    protocol: ProxyProtocol.values.byName(json['protocol'] as String),
    name: json['name'] as String? ?? '',
    address: json['address'] as String? ?? '',
    port: json['port'] as int? ?? 0,
    username: json['username'] as String? ?? '',
    password: json['password'] as String? ?? '',
    transport: TransportSettings.fromJson(
      Map<String, dynamic>.from(json['transport'] as Map? ?? const {}),
    ),
    tls: TlsSettings.fromJson(
      Map<String, dynamic>.from(json['tls'] as Map? ?? const {}),
    ),
    options: Map<String, String>.from(json['options'] as Map? ?? const {}),
    detour: json['detour'] == null
        ? null
        : ProxyProfile.fromJson(
            Map<String, dynamic>.from(json['detour'] as Map),
          ),
    rawOutbound: json['rawOutbound'] == null
        ? null
        : Map<String, dynamic>.from(json['rawOutbound'] as Map),
    rawEngine: json['rawEngine'] == null
        ? null
        : CoreEngine.fromString(json['rawEngine'] as String),
  );

  /// Complete JSON form, including what a share link cannot express.
  Map<String, dynamic> toJson() => withoutNulls({
    'protocol': protocol.name,
    'name': name,
    'address': address,
    'port': port,
    'username': nullIfEmpty(username),
    'password': nullIfEmpty(password),
    'transport': transport.toJson(),
    'tls': tls.toJson(),
    'options': options.isEmpty ? null : options,
    'detour': detour?.toJson(),
    'rawOutbound': rawOutbound,
    'rawEngine': rawEngine?.value,
  });

  String get _identity => jsonEncode(
    toJson()..update(
      'options',
      (_) => {for (final k in options.keys.toList()..sort()) k: options[k]},
      ifAbsent: () => null,
    ),
  );

  @override
  bool operator ==(Object other) =>
      other is ProxyProfile && other._identity == _identity;

  @override
  int get hashCode => _identity.hashCode;

  /// Leaves the credentials out, so that a logged profile does not leak them.
  @override
  String toString() =>
      'ProxyProfile(${protocol.displayName}, $name, $address:$port)';
}

/// Keys of [ProxyProfile.options]. The values are the parameter names used in
/// share links, so an option can be looked up under the name seen in a link.
abstract final class ProfileOption {
  /// Shadowsocks cipher.
  static const method = 'method';

  /// VMess cipher, or the VLESS encryption string.
  static const encryption = 'encryption';

  /// VLESS flow.
  static const flow = 'flow';

  /// VMess alter ID (sing-box only; Xray always uses AEAD).
  static const alterId = 'aid';

  /// VLESS and VMess UDP packet encoding, `xudp` or `packetaddr`.
  static const packetEncoding = 'packetEncoding';

  /// Shadowsocks SIP003 plugin and its options, `name;key=value;...`.
  static const plugin = 'plugin';

  /// Obfuscation type (Hysteria, Snell).
  static const obfs = 'obfs';

  /// Hysteria obfuscation password.
  static const obfsPassword = 'obfs-password';

  /// Snell obfuscation host.
  static const obfsHost = 'obfs-host';

  /// Hysteria2 gecko obfuscation: smallest packet size.
  static const minPacketSize = 'minPacketSize';

  /// Hysteria2 gecko obfuscation: largest packet size.
  static const maxPacketSize = 'maxPacketSize';

  /// Hysteria port hopping: `20000-30000,40000`.
  static const ports = 'mport';

  /// Hysteria port hopping interval in seconds.
  static const hopInterval = 'hop-interval';

  /// Upload bandwidth in Mbit/s (Hysteria).
  static const upMbps = 'up';

  /// Download bandwidth in Mbit/s (Hysteria).
  static const downMbps = 'down';

  /// TUIC congestion control: `bbr`, `cubic` or `new_reno`.
  static const congestionControl = 'congestion_control';

  /// TUIC UDP relay mode: `native` or `quic`.
  static const udpRelayMode = 'udp_relay_mode';

  /// WireGuard and MASQUE peer public key.
  static const publicKey = 'publickey';

  /// WireGuard pre-shared key.
  static const presharedKey = 'presharedkey';

  /// WireGuard and MASQUE interface addresses, comma-separated.
  static const localAddress = 'address';

  /// WireGuard reserved bytes, `1,2,3`.
  static const reserved = 'reserved';

  /// WireGuard MTU.
  static const mtu = 'mtu';

  /// WireGuard and MASQUE DNS servers, comma-separated.
  static const dns = 'dns';

  /// WireGuard keep-alive interval in seconds.
  static const keepAlive = 'keepalive';

  /// SSH private key in OpenSSH or PEM form.
  static const privateKey = 'pk';

  /// SSH private key passphrase.
  static const passphrase = 'passphrase';

  /// SSH host keys, comma-separated.
  static const hostKey = 'hk';

  /// Protocol version (SOCKS `4`, `4a`, `5`; Snell; ShadowTLS).
  static const version = 'version';

  /// Snell user key.
  static const userKey = 'userkey';

  /// Snell v6 mode.
  static const mode = 'mode';

  /// `quic` runs Naive over HTTP/3.
  static const naiveTransport = 'transport';

  /// Naive (`Name: value` separated by CRLF) or MASQUE (JSON) extra headers.
  static const headers = 'extra-headers';
}
