import '../profile/json_values.dart';

/// Where matched traffic goes.
enum RouteTarget {
  /// Through the proxy.
  proxy,

  /// Straight to the destination.
  direct,

  /// Dropped.
  block,
}

/// One custom routing rule.
///
/// [domains] and [ips] are alternatives: the rule matches when either does.
/// [ports], [network] and [protocols] narrow it further. A rule without
/// domains and IPs applies to every destination.
class RoutingRule {
  /// Creates a rule.
  const RoutingRule({
    required this.target,
    this.name = '',
    this.enabled = true,
    this.domains = const [],
    this.ips = const [],
    this.ports = const [],
    this.network,
    this.protocols = const [],
  });

  /// Label for display; the cores do not see it.
  final String name;

  /// A disabled rule is kept but not used.
  final bool enabled;

  /// What to do with matching traffic.
  final RouteTarget target;

  /// `example.com` matches the domain and its subdomains. Prefixes: `full:`
  /// (exact), `keyword:`, `regexp:`, `geosite:` (a category name).
  final List<String> domains;

  /// IP addresses, CIDR ranges, `private`, or `geoip:` with a country code.
  final List<String> ips;

  /// Single ports or ranges: `443`, `1000-2000`.
  final List<String> ports;

  /// `tcp` or `udp`; null matches both.
  final String? network;

  /// Sniffed protocols: `http`, `tls`, `quic`, `bittorrent`.
  final List<String> protocols;

  /// Whether the rule needs geo data (`geosite:` or `geoip:`).
  bool get needsGeoData =>
      domains.any((d) => d.startsWith('geosite:')) ||
      ips.any((ip) => ip.startsWith('geoip:'));

  /// Restores a rule written by [toJson].
  factory RoutingRule.fromJson(Map<String, dynamic> json) => RoutingRule(
    name: json['name'] as String? ?? '',
    enabled: json['enabled'] as bool? ?? true,
    target: enumByName(RouteTarget.values, json['target'], RouteTarget.proxy),
    domains: [...?(json['domains'] as List?)?.cast<String>()],
    ips: [...?(json['ips'] as List?)?.cast<String>()],
    ports: [...?(json['ports'] as List?)?.cast<String>()],
    network: json['network'] as String?,
    protocols: [...?(json['protocols'] as List?)?.cast<String>()],
  );

  /// JSON form.
  Map<String, dynamic> toJson() => withoutNulls({
    'name': name,
    'enabled': enabled,
    'target': target.name,
    'domains': domains,
    'ips': ips,
    'ports': ports,
    'network': network,
    'protocols': protocols,
  });
}

/// Which traffic is proxied, sent directly, or blocked.
class RoutingOptions {
  /// Creates routing options. The defaults need no geo data.
  const RoutingOptions({
    this.bypassLan = true,
    this.directRegion,
    this.blockAds = false,
    this.blockQuic = false,
    this.rules = const [],
  });

  /// Send private and link-local addresses directly.
  final bool bypassLan;

  /// Send one country directly: `ir`, `cn`, `ru` or another two-letter code.
  /// Uses the country's top-level domain, its GeoIP range, and its domain
  /// category where one exists. Needs geo data.
  final String? directRegion;

  /// Block advertising domains. Needs geo data.
  final bool blockAds;

  /// Block QUIC (UDP 443), so that browsers fall back to TCP.
  final bool blockQuic;

  /// Custom rules, evaluated in order before the presets.
  final List<RoutingRule> rules;

  /// The enabled custom rules.
  Iterable<RoutingRule> get activeRules => rules.where((r) => r.enabled);

  /// Whether any preset or rule needs geo data.
  bool get needsGeoData =>
      directRegion != null ||
      blockAds ||
      activeRules.any((r) => r.needsGeoData);

  /// A copy with some fields replaced. Pass an empty string as [directRegion]
  /// to clear it.
  RoutingOptions copyWith({
    bool? bypassLan,
    String? directRegion,
    bool? blockAds,
    bool? blockQuic,
    List<RoutingRule>? rules,
  }) => RoutingOptions(
    bypassLan: bypassLan ?? this.bypassLan,
    directRegion: nullIfEmpty(directRegion ?? this.directRegion),
    blockAds: blockAds ?? this.blockAds,
    blockQuic: blockQuic ?? this.blockQuic,
    rules: rules ?? this.rules,
  );

  /// Restores options written by [toJson].
  factory RoutingOptions.fromJson(Map<String, dynamic> json) => RoutingOptions(
    bypassLan: json['bypassLan'] as bool? ?? true,
    directRegion: nullIfEmpty(json['directRegion'] as String?),
    blockAds: json['blockAds'] as bool? ?? false,
    blockQuic: json['blockQuic'] as bool? ?? false,
    rules: [
      for (final rule in json['rules'] as List? ?? const [])
        RoutingRule.fromJson(Map<String, dynamic>.from(rule as Map)),
    ],
  );

  /// JSON form.
  Map<String, dynamic> toJson() => withoutNulls({
    'bypassLan': bypassLan,
    'directRegion': directRegion,
    'blockAds': blockAds,
    'blockQuic': blockQuic,
    'rules': [for (final rule in rules) rule.toJson()],
  });
}
