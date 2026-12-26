import 'dart:io';

import '../models/v2ray_box_exception.dart';
import '../profile/json_values.dart';
import '../profile/proxy_profile.dart';
import '../profile/transport_settings.dart';
import 'config_options.dart';
import 'routing_options.dart';

/// Tunnel interface addresses.
const tunAddress4 = '172.19.0.1/30';

/// See [tunAddress4].
const tunAddress6 = 'fdfe:dcba:9876::1/126';

/// Private and link-local ranges sent directly by "bypass LAN". 198.18.0.0/15
/// is left out on purpose: it is the fake DNS pool.
const lanRanges = [
  '0.0.0.0/8',
  '10.0.0.0/8',
  '100.64.0.0/10',
  '127.0.0.0/8',
  '169.254.0.0/16',
  '172.16.0.0/12',
  '192.168.0.0/16',
  '224.0.0.0/3',
  '::1/128',
  'fc00::/7',
  'fe80::/10',
  'ff00::/8',
];

/// Region presets with a domain category in the v2fly list, which both cores'
/// geo data are built from.
const _regionCategories = {
  'cn': 'cn',
  'ir': 'category-ir',
  'ru': 'category-ru',
};

/// [routing] written out as an ordered list of rules.
List<RoutingRule> expandRules(RoutingOptions routing) {
  final region = routing.directRegion?.toLowerCase();
  final category = _regionCategories[region];
  return [
    if (routing.blockQuic)
      const RoutingRule(
        target: RouteTarget.block,
        network: 'udp',
        ports: ['443'],
      ),
    ...routing.activeRules,
    if (routing.bypassLan)
      const RoutingRule(target: RouteTarget.direct, ips: ['private']),
    if (routing.blockAds)
      const RoutingRule(
        target: RouteTarget.block,
        domains: ['geosite:category-ads-all'],
      ),
    if (region != null)
      RoutingRule(
        target: RouteTarget.direct,
        domains: [region, if (category != null) 'geosite:$category'],
        ips: ['geoip:$region'],
      ),
  ];
}

/// Names that are routed directly and so are resolved by the direct DNS.
List<String> directDomains(RoutingOptions routing) => [
  for (final rule in expandRules(routing))
    // A rule limited to a port or protocol says nothing about the lookup.
    if (rule.target == RouteTarget.direct &&
        rule.ports.isEmpty &&
        rule.network == null &&
        rule.protocols.isEmpty)
      ...rule.domains,
];

/// Whether [text] is an IP address.
bool isIp(String text) => InternetAddress.tryParse(text) != null;

/// A DNS server address split into parts.
class DnsAddress {
  /// Creates an address; [parse] is the usual way.
  const DnsAddress(this.scheme, this.host, this.port, this.path);

  /// `udp`, `tcp`, `tls`, `https`, `h3` or `quic`.
  final String scheme;

  /// Host name or IP address.
  final String host;

  /// Port; null for the default of [scheme].
  final int? port;

  /// Path of `https` and `h3` servers, or empty.
  final String path;

  /// Parses `8.8.8.8`, `8.8.8.8:53`, `tcp://8.8.8.8`, `https://host/path`.
  static DnsAddress parse(String text) {
    final trimmed = text.trim();
    Never fail(String why) => throw V2rayBoxException(
      V2rayBoxErrorCode.invalidConfig,
      'DNS server "$trimmed": $why',
    );
    if (isIp(trimmed)) return DnsAddress('udp', trimmed, null, '');
    final uri = Uri.tryParse(
      trimmed.contains('://') ? trimmed : 'udp://$trimmed',
    );
    if (uri == null || uri.host.isEmpty) fail('not an address');
    if (!const {
      'udp',
      'tcp',
      'tls',
      'https',
      'h3',
      'quic',
    }.contains(uri.scheme)) {
      fail('unknown scheme "${uri.scheme}"');
    }
    return DnsAddress(
      uri.scheme,
      uri.host,
      uri.hasPort && uri.port != 0 ? uri.port : null,
      uri.path,
    );
  }

  /// Like [parse], for the direct server, which nothing could resolve.
  static DnsAddress parseDirect(String text) {
    final address = parse(text);
    if (isIp(address.host)) return address;
    throw V2rayBoxException(
      V2rayBoxErrorCode.invalidConfig,
      'Direct DNS server "$text": must be an IP address, not a host name',
    );
  }
}

/// The TLS server name of [p]: its own, else the HTTP host it sends, else the
/// server address.
String effectiveServerName(ProxyProfile p) {
  if (p.tls.serverName case final sni?) return sni;
  final host = splitList(p.transport.authority ?? p.transport.host).firstOrNull;
  if (p.transport.type != TransportType.tcp && host != null && !isIp(host)) {
    return host;
  }
  return p.address;
}

/// Splits Xray's `/path?ed=2048` WebSocket early-data notation.
(String, int?) splitEarlyData(String? path) {
  final match = RegExp(r'^(.*?)[?&]ed=(\d+)(.*)$').firstMatch(path ?? '');
  if (match == null) return (path ?? '/', null);
  return ('${match[1]}${match[3]}', int.parse(match[2]!));
}

/// `address` values of WireGuard-like interfaces, each with a prefix length.
List<String> interfaceAddresses(String? text) => [
  for (final a in splitList(text ?? '172.16.0.2/32'))
    a.contains('/') ? a : '$a/${a.contains(':') ? 128 : 32}',
];

/// WireGuard's three reserved bytes, from `1,2,3` or base64.
List<int>? reservedBytes(String? text) {
  if (text == null) return null;
  final parts = splitList(text.replaceAll(RegExp(r'[\[\]]'), ''))
      .map(int.tryParse)
      .toList();
  return parts.length == 3 && !parts.contains(null) ? parts.cast<int>() : null;
}

/// Whether IPv6 is on at all.
bool usesIpv6(ConfigOptions options) => options.ipv6Mode != Ipv6Mode.disable;

/// Host names of [p]'s server and of the detours in front of it.
Iterable<String> serverNames(ProxyProfile p) sync* {
  if (p.address.isNotEmpty && !isIp(p.address)) yield p.address;
  if (p.detour case final detour?) yield* serverNames(detour);
}
