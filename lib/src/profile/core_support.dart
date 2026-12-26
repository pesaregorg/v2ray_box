import 'dart:convert';
import 'dart:io';

import '../models/core_engine.dart';
import 'json_values.dart';
import 'link/share_link_parser.dart' show amneziaKeys;
import 'proxy_profile.dart';
import 'proxy_protocol.dart';
import 'tls_settings.dart';
import 'transport_settings.dart';

/// Why [engine] cannot run [p], or null when it can. The rules follow
/// Xray-core v26.12.22 and sing-box v1.14.11.
String? profileUnsupportedReason(ProxyProfile p, CoreEngine engine) {
  final own = p.protocol == ProxyProtocol.custom
      ? (p.rawEngine == engine
            ? null
            : 'This outbound was written for ${p.rawEngine?.value}')
      : _amnezia(p) ?? (engine == CoreEngine.xray ? _xray(p) : _singbox(p));
  if (own != null) return own;
  final detour = p.detour;
  final reason = detour == null
      ? null
      : profileUnsupportedReason(detour, engine);
  return reason == null ? null : 'Detour: $reason';
}

String? _amnezia(ProxyProfile p) => amneziaKeys.any(p.options.containsKey)
    ? 'AmneziaWG is supported by neither core'
    : null;

const _singboxOnly = {
  ProxyProtocol.tuic,
  ProxyProtocol.hysteria,
  ProxyProtocol.ssh,
  ProxyProtocol.anytls,
  ProxyProtocol.naive,
  ProxyProtocol.snell,
  ProxyProtocol.shadowtls,
};

/// Shadowsocks ciphers Xray-core accepts.
const _xrayCiphers = {
  'aes-128-gcm',
  'aes-256-gcm',
  'chacha20-poly1305',
  'chacha20-ietf-poly1305',
  'xchacha20-poly1305',
  'xchacha20-ietf-poly1305',
  '2022-blake3-aes-128-gcm',
  '2022-blake3-aes-256-gcm',
  '2022-blake3-chacha20-poly1305',
};

String? _xray(ProxyProfile p) {
  final tls = p.tls;
  final type = p.transport.type;
  if (_singboxOnly.contains(p.protocol)) {
    return '${p.protocol.displayName} needs sing-box; Xray does not have it';
  }
  if (type == TransportType.http || type == TransportType.quic) {
    return 'Xray removed the ${type.linkName} transport; use sing-box';
  }
  if (tls.security == TlsSecurity.reality &&
      !const {
        TransportType.tcp,
        TransportType.xhttp,
        TransportType.grpc,
      }.contains(type)) {
    return 'Xray runs REALITY only over TCP, XHTTP and gRPC';
  }
  if (tls.security == TlsSecurity.tls &&
      tls.insecure &&
      tls.pinnedCertSha256 == null) {
    return 'Xray can no longer skip certificate verification '
        '(allowInsecure). Use sing-box, pin the certificate (pcs), or turn '
        '"insecure" off if the certificate is valid';
  }
  final plaintext =
      !tls.enabled &&
      (p.protocol == ProxyProtocol.trojan ||
          (p.protocol == ProxyProtocol.vless &&
              p.options[ProfileOption.encryption] == null));
  if (plaintext && !isPrivateHost(p.address)) {
    return 'Xray refuses ${p.protocol.displayName} without encryption to a '
        'public address; use sing-box';
  }
  if (p.protocol == ProxyProtocol.shadowsocks) {
    final method = p.options[ProfileOption.method] ?? '';
    if (!_xrayCiphers.contains(method)) {
      return 'Xray does not have the Shadowsocks cipher "$method"';
    }
    final plugin = p.options[ProfileOption.plugin];
    if (plugin != null && !isSimpleObfsHttp(plugin)) {
      return 'Xray cannot run Shadowsocks plugins; use sing-box';
    }
  }
  if (p.protocol == ProxyProtocol.socks &&
      (p.options[ProfileOption.version] ?? '5') != '5') {
    return 'Xray only speaks SOCKS5; use sing-box';
  }
  return _hysteriaObfs(p);
}

String? _singbox(ProxyProfile p) {
  final tls = p.tls;
  final t = p.transport;
  if (p.protocol == ProxyProtocol.masque) {
    return 'MASQUE needs Xray; sing-box does not have it';
  }
  if (t.type == TransportType.xhttp || t.type == TransportType.kcp) {
    return 'sing-box does not have the ${t.type.linkName} transport; use Xray';
  }
  if (t.finalMask != null && !_isClientOnlyMask(t.finalMask!)) {
    return 'finalmask needs Xray';
  }
  if (t.headerType == 'http' && tls.enabled) {
    return 'sing-box cannot send an HTTP header inside TLS; use Xray';
  }
  if (p.protocol == ProxyProtocol.vless) {
    if (p.options[ProfileOption.encryption] != null) {
      return 'VLESS encryption needs Xray';
    }
    final flow = p.options[ProfileOption.flow];
    if (flow != null && !flow.startsWith('xtls-rprx-vision')) {
      return 'sing-box does not have the VLESS flow "$flow"';
    }
  }
  if (tls.mldsa65Verify != null) {
    return 'sing-box cannot check the REALITY ML-DSA-65 signature; use Xray';
  }
  if (tls.pinnedCertSha256 != null || tls.verifyNames != null) {
    return 'sing-box cannot pin a certificate hash or verify other names; '
        'use Xray';
  }
  if (p.protocol == ProxyProtocol.shadowsocks) {
    if (t.type != TransportType.tcp || t.headerType != null || tls.enabled) {
      return 'sing-box runs Shadowsocks only without a transport or TLS; '
          'use Xray';
    }
    final plugin = p.options[ProfileOption.plugin]?.split(';').first;
    if (plugin != null && !_singboxPlugins.contains(plugin)) {
      return 'sing-box does not have the Shadowsocks plugin "$plugin"';
    }
  }
  return _hysteriaObfs(p);
}

const _singboxPlugins = {
  'obfs-local',
  'simple-obfs',
  'v2ray-plugin',
  'shadow-tls',
};

String? _hysteriaObfs(ProxyProfile p) {
  if (p.protocol != ProxyProtocol.hysteria2) return null;
  final obfs = p.options[ProfileOption.obfs];
  return obfs == null || obfs == 'salamander' || obfs == 'gecko'
      ? null
      : 'Unknown Hysteria2 obfuscation "$obfs"';
}

/// Whether [plugin] is simple-obfs in HTTP mode, which Xray's raw transport
/// can imitate.
bool isSimpleObfsHttp(String plugin) =>
    plugin.startsWith(RegExp('(obfs-local|simple-obfs)')) &&
    plugin.split(';').contains('obfs=http');

/// Whether a finalmask only shapes the client's own packets, so that a server
/// works without it.
bool _isClientOnlyMask(String finalMask) {
  final Object? mask;
  try {
    mask = jsonDecode(finalMask);
  } on FormatException {
    return false;
  }
  if (mask is! Map) return false;
  bool only(Object? list, String type) =>
      list == null ||
      (list is List && list.every((m) => m is Map && m['type'] == type));
  return only(mask['tcp'], 'fragment') && only(mask['udp'], 'noise');
}

/// Whether [host] is a loopback, private or link-local address or name, by the
/// rules Xray applies to unencrypted outbounds.
bool isPrivateHost(String host) {
  final ip = InternetAddress.tryParse(host);
  if (ip == null) {
    final name = nullIfEmpty(host.toLowerCase().replaceAll(RegExp(r'\.$'), ''));
    return name != null &&
        const [
          'lan',
          'localdomain',
          'example',
          'invalid',
          'localhost',
          'test',
          'local',
          'home.arpa',
        ].any((suffix) => name == suffix || name.endsWith('.$suffix'));
  }
  final b = ip.rawAddress;
  if (ip.isLoopback || ip.isLinkLocal) return true;
  if (ip.type == InternetAddressType.IPv6) return b[0] & 0xfe == 0xfc;
  return b[0] == 10 ||
      (b[0] == 172 && b[1] & 0xf0 == 16) ||
      (b[0] == 192 && b[1] == 168);
}
