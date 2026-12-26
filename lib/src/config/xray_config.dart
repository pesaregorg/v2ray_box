import 'package:flutter/foundation.dart';

import '../models/v2ray_box_exception.dart';
import '../profile/json_values.dart';
import 'config_common.dart';
import 'config_options.dart';
import 'connection_spec.dart';
import 'outbound_group_type.dart';
import 'routing_options.dart';
import 'xray_outbound.dart';

const _dnsRemote = 'dns-remote';

/// Tag of the resolver that is reached without the proxy.
const dnsDirectTag = 'dns-direct';

/// Android forbids listing the network interfaces, which Xray does to pick a
/// name when none is given.
const androidTunName = 'xray0';

/// The Xray-core configuration for [spec].
Map<String, dynamic> buildXrayConfig(ConnectionSpec spec) {
  final o = spec.options;
  final group = spec.isGroup;
  final fakeDns = o.dns.fakeDns && spec.isVpn;
  final proxy = {group ? 'balancerTag' : 'outboundTag': 'proxy'};
  final rules = expandRules(o.routing);
  return {
    'env': xrayEnvironment(spec),
    'log': xrayLog(o.logLevel),
    'inbounds': [
      if (spec.isVpn) xrayTunInbound(spec, fakeDns: fakeDns),
      ...xrayLocalInbounds(spec),
    ],
    'outbounds': [
      for (final (i, p) in spec.profiles.indexed)
        ...buildXrayOutbounds(p, spec.memberTags[i], o),
      {
        'tag': 'direct',
        'protocol': 'freedom',
        'streamSettings': {
          'sockopt': {'domainStrategy': xrayDomainStrategy(o.ipv6Mode)},
        },
      },
      {
        'tag': 'block',
        'protocol': 'freedom',
        'settings': {
          'firewall': [
            {'action': 'block', 'delay': 0},
          ],
        },
      },
      if (spec.isVpn) {'tag': 'dns-out', 'protocol': 'dns'},
    ],
    'dns': _dns(spec, fakeDns: fakeDns),
    if (fakeDns)
      'fakeDns': [
        {'ipPool': '198.18.0.0/15', 'poolSize': 65535},
        if (usesIpv6(o)) {'ipPool': '2001:2::/48', 'poolSize': 65535},
      ],
    'routing': {
      // Resolving names for IP rules costs a lookup, so only on demand.
      'domainStrategy': rules.any((r) => r.ips.any((ip) => ip != 'private'))
          ? 'IPIfNonMatch'
          : 'AsIs',
      if (group) 'balancers': [_balancer(spec)],
      'rules': [
        {
          'inboundTag': [dnsDirectTag],
          'outboundTag': 'direct',
        },
        {
          'inboundTag': [_dnsRemote],
          ...proxy,
        },
        if (spec.isVpn)
          {
            'inboundTag': ['tun-in'],
            'port': '53',
            'outboundTag': 'dns-out',
          },
        // iOS routes IPv6 into the tunnel even when it is switched off, so
        // that it cannot leak around it. Refuse it here.
        if (spec.isVpn && spec.isIos && !usesIpv6(o))
          {
            'ip': ['::/0'],
            'outboundTag': 'block',
          },
        for (final rule in rules) ..._rules(rule, proxy),
        // A balancer is not an outbound, so it cannot be the default one.
        if (group) {'network': 'tcp,udp', ...proxy},
      ],
    },
    // Load balancing needs it too, to skip servers that do not answer.
    if (group)
      'observatory': {
        'subjectSelector': ['proxy-'],
        'probeURL': o.connectionTestUrl,
        'probeInterval': '${o.connectionTestInterval.inSeconds}s',
        'enableConcurrency': true,
      },
    ...xrayStats(spec.statsPort),
  };
}

/// Root `env` values: static settings Xray reads like environment variables.
Map<String, String> xrayEnvironment(ConnectionSpec spec) => {
  if (spec.dataDirectory.isNotEmpty) 'xray.location.asset': spec.dataDirectory,
  // Lets libXray drop open connections when the network changes (Android and
  // iOS; the desktop executable does not read it).
  if (!spec.isDesktop) 'libxray.conntrack': 'true',
};

/// The `log` object for [level].
Map<String, dynamic> xrayLog(LogLevel level) => {
  'logLevel': level.name,
  // One line per connection, which only helps while debugging.
  if (level.index > LogLevel.info.index) 'access': 'none',
};

/// Counters and the loopback endpoint that serves them.
Map<String, dynamic> xrayStats(int port) => {
  'stats': <String, dynamic>{},
  'policy': {
    'system': {
      'statsInboundUplink': true,
      'statsInboundDownlink': true,
      'statsOutboundUplink': true,
      'statsOutboundDownlink': true,
    },
  },
  'metrics': {'listen': '127.0.0.1:$port'},
};

/// The tunnel inbound of VPN mode.
Map<String, dynamic> xrayTunInbound(
  ConnectionSpec spec, {
  bool fakeDns = false,
}) {
  final o = spec.options;
  final v6 = usesIpv6(o);
  return {
    'tag': 'tun-in',
    'protocol': 'tun',
    'settings': {
      if (spec.isAndroid) 'name': androidTunName,
      'mtu': o.tun.mtu,
      // On mobile the system service configures the device.
      if (spec.isDesktop) ...{
        'gateway': [tunAddress4, if (v6) tunAddress6],
        'dns': tunDnsServers(o),
        // On Linux Xray adds these routes with metric 1, and a single
        // default route would lose against an existing one with metric 0.
        // Two halves are more specific and always win. On macOS Xray splits
        // the route itself.
        'autoSystemRoutingTable': spec.platform == TargetPlatform.linux
            ? [
                '0.0.0.0/1',
                '128.0.0.0/1',
                if (v6) ...['::/1', '8000::/1'],
              ]
            : ['0.0.0.0/0', if (v6) '::/0'],
        if (spec.platform == TargetPlatform.linux)
          'autoSystemDnsToGateway': true,
        if (spec.platform == TargetPlatform.windows)
          // Besides DNS, block an IP version that has no route into the
          // tunnel (IPv6 when it is switched off), so that it cannot leak.
          'autoSystemWfpBlockLeak': ['dns', 'misconfigtun'],
      },
    },
    'sniffing': _sniffing(o, fakeDns: fakeDns),
  };
}

/// Resolver addresses announced for the tunnel. The core answers whatever is
/// sent to port 53, so any address outside the LAN ranges does.
List<String> tunDnsServers(ConfigOptions o) => [
  if (o.ipv6Mode != Ipv6Mode.only) '1.1.1.1',
  if (usesIpv6(o)) '2606:4700:4700::1111',
];

/// The local SOCKS and HTTP ports.
List<Map<String, dynamic>> xrayLocalInbounds(ConnectionSpec spec) {
  final o = spec.options;
  final listen = o.allowLan ? '0.0.0.0' : '127.0.0.1';
  final users = [
    {'user': o.proxyUsername, 'pass': o.proxyPassword},
  ];
  return [
    {
      'tag': 'socks-in',
      'protocol': 'socks',
      'listen': listen,
      'port': spec.socksPort,
      'settings': {
        'auth': o.hasProxyAuth ? 'password' : 'noauth',
        if (o.hasProxyAuth) 'users': users,
        'udp': true,
      },
      'sniffing': _sniffing(o),
    },
    {
      'tag': 'http-in',
      'protocol': 'http',
      'listen': listen,
      'port': spec.httpPort,
      if (o.hasProxyAuth) 'settings': {'users': users},
      'sniffing': _sniffing(o),
    },
  ];
}

/// Fake DNS needs the inbound to map placeholder addresses back to names even
/// when [ConfigOptions.sniffing] is off.
Map<String, dynamic> _sniffing(ConfigOptions o, {bool fakeDns = false}) => {
  'enabled': o.sniffing || fakeDns,
  'destOverride': [
    if (fakeDns) 'fakedns',
    if (o.sniffing) ...['http', 'tls', 'quic'],
  ],
  'routeOnly': o.sniffRouteOnly && !fakeDns,
};

Map<String, dynamic> _dns(ConnectionSpec spec, {required bool fakeDns}) {
  final o = spec.options;
  final direct = DnsAddress.parseDirect(o.dns.direct);
  final remote = DnsAddress.parse(o.dns.remote);
  // The first hop's name must not depend on the proxy it leads to.
  final servers = {
    for (final p in spec.profiles)
      for (final host in serverNames(p)) 'full:$host',
  };
  return {
    'queryStrategy': switch (o.ipv6Mode) {
      Ipv6Mode.disable => 'UseIPv4',
      Ipv6Mode.only => 'UseIPv6',
      _ => 'UseIP',
    },
    'servers': [
      {
        ..._dnsServer(direct),
        'tag': dnsDirectTag,
        'domains': [
          ...servers,
          if (!isIp(remote.host)) 'full:${remote.host}',
          ...directDomains(o.routing).map(_domain),
        ],
        'skipFallback': true,
        'finalQuery': true,
      },
      if (fakeDns) 'fakedns',
      {..._dnsServer(remote), 'tag': _dnsRemote},
    ],
  };
}

/// A resolver for server names only (auxiliary instances).
Map<String, dynamic> xrayDirectDns(ConfigOptions o) => {
  'servers': [
    {..._dnsServer(DnsAddress.parseDirect(o.dns.direct)), 'tag': dnsDirectTag},
  ],
};

Map<String, dynamic> _dnsServer(DnsAddress a) {
  final host = a.host.contains(':') ? '[${a.host}]' : a.host;
  final port = a.port == null ? '' : ':${a.port}';
  return switch (a.scheme) {
    'udp' => withoutNulls({'address': a.host, 'port': a.port}),
    'tcp' => {'address': 'tcp://$host$port'},
    'https' => {
      'address': 'https://$host$port${a.path.isEmpty ? '/dns-query' : a.path}',
    },
    _ => throw V2rayBoxException(
      V2rayBoxErrorCode.unsupported,
      'Xray does not support ${a.scheme}:// DNS servers; use https:// or tcp://',
    ),
  };
}

Map<String, dynamic> _balancer(ConnectionSpec spec) => {
  'tag': 'proxy',
  'selector': ['proxy-'],
  'strategy': {
    'type': spec.group == OutboundGroupType.urlTest
        ? 'leastPing'
        : 'roundRobin',
  },
  // Used until the first test has finished.
  'fallbackTag': spec.memberTags.first,
};

/// Xray joins the fields of a rule with AND, so domains and IPs need a rule
/// each.
Iterable<Map<String, dynamic>> _rules(
  RoutingRule rule,
  Map<String, String> proxy,
) sync* {
  final base = {
    if (rule.ports.isNotEmpty) 'port': rule.ports.join(','),
    'network': ?rule.network,
    if (rule.protocols.isNotEmpty) 'protocol': rule.protocols,
    ...switch (rule.target) {
      RouteTarget.proxy => proxy,
      RouteTarget.direct => {'outboundTag': 'direct'},
      RouteTarget.block => {'outboundTag': 'block'},
    },
  };
  if (rule.domains.isNotEmpty) {
    yield {'domain': rule.domains.map(_domain).toList(), ...base};
  }
  if (rule.ips.isNotEmpty) {
    yield {
      'ip': [
        for (final ip in rule.ips)
          if (ip == 'private') ...lanRanges else ip,
      ],
      ...base,
    };
  }
  final hasCondition =
      rule.ports.isNotEmpty ||
      rule.network != null ||
      rule.protocols.isNotEmpty;
  if (rule.domains.isEmpty && rule.ips.isEmpty) {
    yield hasCondition ? base : {'network': 'tcp,udp', ...base};
  }
}

String _domain(String domain) =>
    domain.startsWith(RegExp('(full|keyword|regexp|geosite|domain):'))
    ? domain
    : 'domain:$domain';
