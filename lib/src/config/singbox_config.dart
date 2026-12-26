import '../profile/json_values.dart';
import 'config_common.dart';
import 'config_options.dart';
import 'connection_spec.dart';
import 'outbound_group_type.dart';
import 'routing_options.dart';
import 'singbox_outbound.dart';

const _dnsRemote = 'dns-remote';
const _dnsDirect = 'dns-direct';
const _dnsFake = 'dns-fake';
const _ruleSetClient = 'rule-set-download';

/// The sing-box configuration for [spec].
Map<String, dynamic> buildSingboxConfig(ConnectionSpec spec) {
  final o = spec.options;
  final tun = spec.isVpn && !spec.isAndroid;
  final fakeDns = o.dns.fakeDns && spec.isVpn;
  final rules = expandRules(o.routing);
  final ruleSets = {for (final rule in rules) ..._ruleSetTags(rule)};
  final nodes = SingboxOutbounds();
  for (final (i, p) in spec.profiles.indexed) {
    nodes.add(p, spec.memberTags[i], o);
  }
  return {
    'log': singboxLog(o.logLevel),
    'dns': _dns(o, fakeDns: fakeDns),
    'inbounds': [if (tun) singboxTunInbound(spec), singboxMixedInbound(spec)],
    if (nodes.endpoints.isNotEmpty) 'endpoints': nodes.endpoints,
    'outbounds': [
      if (spec.isGroup) _group(spec),
      ...nodes.outbounds,
      {'type': 'direct', 'tag': 'direct'},
    ],
    'route': {
      'rules': [
        if (o.sniffing) {'action': 'sniff'},
        if (spec.isVpn) ...[
          {'port': 53, 'action': 'hijack-dns'},
          if (o.sniffing) {'protocol': 'dns', 'action': 'hijack-dns'},
        ],
        ..._rules(rules, o),
      ],
      if (ruleSets.isNotEmpty) ...{
        'rule_set': [
          for (final tag in ruleSets)
            {
              'type': 'remote',
              'tag': tag,
              'format': 'binary',
              'url': _ruleSetUrl(tag),
              'http_client': _ruleSetClient,
            },
        ],
      },
      'final': 'proxy',
      'default_domain_resolver': singboxResolver(o),
      // Mobile platforms keep the core's own sockets out of the tunnel; on
      // Android the app is excluded from it.
      if (tun) 'auto_detect_interface': true,
    },
    if (ruleSets.isNotEmpty)
      'http_clients': [
        {'tag': _ruleSetClient, 'detour': 'proxy'},
      ],
    'experimental': {
      ...singboxClashApi(spec),
      'cache_file': {
        'enabled': true,
        'path': 'cache.db',
        if (fakeDns) 'store_fakeip': true,
      },
    },
  };
}

/// The `log` object for [level].
Map<String, dynamic> singboxLog(LogLevel level) => level == LogLevel.none
    ? {'disabled': true}
    : {
        'level': level == LogLevel.warning ? 'warn' : level.name,
        'timestamp': true,
      };

/// The control and statistics endpoint.
Map<String, dynamic> singboxClashApi(ConnectionSpec spec) => {
  'clash_api': {
    'external_controller': '127.0.0.1:${spec.statsPort}',
    'secret': spec.secret,
  },
};

/// The tunnel inbound of VPN mode on iOS and desktop.
Map<String, dynamic> singboxTunInbound(ConnectionSpec spec) {
  final o = spec.options;
  return {
    'type': 'tun',
    'tag': 'tun-in',
    'address': [tunAddress4, if (usesIpv6(o)) tunAddress6],
    'mtu': o.tun.mtu,
    'auto_route': true,
    // On iOS the system enforces the routes.
    if (spec.isDesktop) 'strict_route': o.tun.strictRoute,
    // iOS takes the routes from this inbound and ignores TunSpec, so the LAN
    // ranges are kept out of the tunnel here.
    if (spec.isIos && o.routing.bypassLan) 'route_exclude_address': lanRanges,
    'stack': o.tun.stack.name,
  };
}

/// The local port, SOCKS and HTTP in one.
Map<String, dynamic> singboxMixedInbound(ConnectionSpec spec) {
  final o = spec.options;
  return {
    'type': 'mixed',
    'tag': 'mixed-in',
    'listen': o.allowLan ? '0.0.0.0' : '127.0.0.1',
    'listen_port': spec.socksPort,
    if (o.hasProxyAuth)
      'users': [
        {'username': o.proxyUsername, 'password': o.proxyPassword},
      ],
  };
}

String _strategy(Ipv6Mode mode) => switch (mode) {
  Ipv6Mode.disable => 'ipv4_only',
  Ipv6Mode.preferIpv4 => 'prefer_ipv4',
  Ipv6Mode.preferIpv6 => 'prefer_ipv6',
  Ipv6Mode.only => 'ipv6_only',
};

/// How outbounds resolve their server's name.
Map<String, dynamic> singboxResolver(ConfigOptions o) => {
  'server': _dnsDirect,
  'strategy': _strategy(o.ipv6Mode),
};

/// The resolver for server names, without the proxy in front of it.
Map<String, dynamic> singboxDirectDns(ConfigOptions o) =>
    _dnsServer(DnsAddress.parseDirect(o.dns.direct), _dnsDirect);

Map<String, dynamic> _dns(ConfigOptions o, {required bool fakeDns}) {
  final remote = DnsAddress.parse(o.dns.remote);
  final direct = directDomains(o.routing);
  return {
    'servers': [
      {
        ..._dnsServer(remote, _dnsRemote),
        'detour': 'proxy',
        if (!isIp(remote.host)) 'domain_resolver': _dnsDirect,
      },
      singboxDirectDns(o),
      if (fakeDns)
        {
          'type': 'fakeip',
          'tag': _dnsFake,
          'inet4_range': '198.18.0.0/15',
          if (usesIpv6(o)) 'inet6_range': '2001:2::/48',
        },
    ],
    'rules': [
      if (direct.isNotEmpty)
        {..._domainFields(direct), 'action': 'route', 'server': _dnsDirect},
      if (fakeDns)
        {
          'query_type': ['A', if (usesIpv6(o)) 'AAAA'],
          'action': 'route',
          'server': _dnsFake,
        },
    ],
    'final': _dnsRemote,
    'strategy': _strategy(o.ipv6Mode),
  };
}

Map<String, dynamic> _dnsServer(DnsAddress a, String tag) => withoutNulls({
  'type': a.scheme,
  'tag': tag,
  'server': a.host,
  'server_port': a.port,
  if (a.path.isNotEmpty && (a.scheme == 'https' || a.scheme == 'h3'))
    'path': a.path,
});

Map<String, dynamic> _group(ConnectionSpec spec) =>
    spec.group == OutboundGroupType.selector
    ? {
        'type': 'selector',
        'tag': 'proxy',
        'outbounds': spec.memberTags,
        'interrupt_exist_connections': true,
      }
    : {
        'type': 'urltest',
        'tag': 'proxy',
        'outbounds': spec.memberTags,
        'url': spec.options.connectionTestUrl,
        'interval': '${spec.options.connectionTestInterval.inSeconds}s',
        // The core refuses an interval above the idle timeout.
        'idle_timeout':
            '${spec.options.connectionTestInterval.inSeconds + 1800}s',
      };

Iterable<Map<String, dynamic>> _rules(
  List<RoutingRule> rules,
  ConfigOptions o,
) sync* {
  var resolved = false;
  for (final rule in rules) {
    final base = {
      if (rule.ports.isNotEmpty) ..._portFields(rule.ports),
      'network': ?rule.network,
      if (rule.protocols.isNotEmpty) 'protocol': rule.protocols,
      ...switch (rule.target) {
        RouteTarget.proxy => {'action': 'route', 'outbound': 'proxy'},
        RouteTarget.direct => {'action': 'route', 'outbound': 'direct'},
        RouteTarget.block => {'action': 'reject'},
      },
    };
    if (rule.domains.isNotEmpty) {
      yield {..._domainFields(rule.domains), ...base};
    }
    if (rule.ips.isNotEmpty) {
      // An IP rule does not see a name's addresses until it is resolved.
      if (!resolved && rule.ips.any((ip) => ip != 'private')) {
        resolved = true;
        yield {'action': 'resolve', 'strategy': _strategy(o.ipv6Mode)};
      }
      yield {..._ipFields(rule.ips), ...base};
    }
    if (rule.domains.isEmpty && rule.ips.isEmpty) {
      yield base.length > (rule.target == RouteTarget.block ? 1 : 2)
          ? base
          : {
              'network': ['tcp', 'udp'],
              ...base,
            };
    }
  }
}

Map<String, dynamic> _portFields(List<String> ports) {
  final single = [for (final p in ports) ?int.tryParse(p)];
  final ranges = [
    for (final p in ports)
      if (p.contains('-')) p.replaceFirst('-', ':'),
  ];
  return {
    if (single.isNotEmpty) 'port': single,
    if (ranges.isNotEmpty) 'port_range': ranges,
  };
}

Map<String, dynamic> _domainFields(List<String> domains) {
  final fields = <String, List<String>>{};
  for (final domain in domains) {
    final colon = domain.indexOf(':');
    final (key, value) = switch (colon < 0 ? '' : domain.substring(0, colon)) {
      'full' => ('domain', domain.substring(colon + 1)),
      'keyword' => ('domain_keyword', domain.substring(colon + 1)),
      'regexp' => ('domain_regex', domain.substring(colon + 1)),
      'geosite' => ('rule_set', 'geosite-${domain.substring(colon + 1)}'),
      'domain' => ('domain_suffix', domain.substring(colon + 1)),
      _ => ('domain_suffix', domain),
    };
    (fields[key] ??= []).add(value);
  }
  return fields;
}

Map<String, dynamic> _ipFields(List<String> ips) {
  final sets = [
    for (final ip in ips)
      if (ip.startsWith('geoip:')) 'geoip-${ip.substring(6)}',
  ];
  final cidrs = [
    for (final ip in ips)
      if (ip != 'private' && !ip.startsWith('geoip:')) ip,
  ];
  return {
    if (ips.contains('private')) 'ip_is_private': true,
    if (cidrs.isNotEmpty) 'ip_cidr': cidrs,
    if (sets.isNotEmpty) 'rule_set': sets,
  };
}

Iterable<String> _ruleSetTags(RoutingRule rule) => [
  for (final d in rule.domains)
    if (d.startsWith('geosite:')) 'geosite-${d.substring(8)}',
  for (final ip in rule.ips)
    if (ip.startsWith('geoip:')) 'geoip-${ip.substring(6)}',
];

String _ruleSetUrl(String tag) =>
    'https://raw.githubusercontent.com/SagerNet/'
    '${tag.startsWith('geoip-') ? 'sing-geoip' : 'sing-geosite'}'
    '/rule-set/$tag.srs';
