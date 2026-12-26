import '../profile/json_values.dart';
import 'routing_options.dart';

/// Core log verbosity.
enum LogLevel {
  /// Everything.
  debug,

  /// Connections and state changes.
  info,

  /// Problems that do not stop the connection.
  warning,

  /// Failures only.
  error,

  /// No log.
  none,
}

/// How IPv6 is used.
enum Ipv6Mode {
  /// IPv4 only; the tunnel gets no IPv6 address.
  disable,

  /// Both, IPv4 first.
  preferIpv4,

  /// Both, IPv6 first.
  preferIpv6,

  /// IPv6 only.
  only,
}

/// Name resolution inside the core.
class DnsOptions {
  /// Creates DNS options.
  const DnsOptions({
    this.remote = 'https://8.8.8.8/dns-query',
    this.direct = '1.1.1.1',
    this.fakeDns = false,
  });

  /// Resolver for proxied names, reached through the proxy. Forms:
  /// `8.8.8.8`, `tcp://8.8.8.8`, `tls://8.8.8.8` (sing-box only),
  /// `https://8.8.8.8/dns-query`.
  final String remote;

  /// Resolver for the proxy server's own name and for names routed directly,
  /// reached without the proxy. Same forms as [remote]; must be an IP address,
  /// never a host name.
  final String direct;

  /// Answer lookups with placeholder addresses, so that the proxy resolves
  /// names. Only useful in VPN mode.
  final bool fakeDns;

  /// A copy with some fields replaced.
  DnsOptions copyWith({String? remote, String? direct, bool? fakeDns}) =>
      DnsOptions(
        remote: remote ?? this.remote,
        direct: direct ?? this.direct,
        fakeDns: fakeDns ?? this.fakeDns,
      );

  /// Restores options written by [toJson].
  factory DnsOptions.fromJson(Map<String, dynamic> json) => DnsOptions(
    remote: json['remote'] as String? ?? const DnsOptions().remote,
    direct: json['direct'] as String? ?? const DnsOptions().direct,
    fakeDns: json['fakeDns'] as bool? ?? false,
  );

  /// JSON form.
  Map<String, dynamic> toJson() => {
    'remote': remote,
    'direct': direct,
    'fakeDns': fakeDns,
  };
}

/// IP stack of sing-box's TUN device.
enum TunStack {
  /// System for TCP, gVisor for UDP.
  mixed,

  /// The operating system's stack.
  system,

  /// gVisor user-space stack.
  gvisor,
}

/// The tunnel device in VPN mode.
class TunOptions {
  /// Creates tunnel options.
  const TunOptions({
    this.mtu = 1500,
    this.stack = TunStack.mixed,
    this.strictRoute = true,
  });

  /// Interface MTU.
  final int mtu;

  /// sing-box only; Xray has one built-in stack.
  final TunStack stack;

  /// Prevent traffic from leaking past the tunnel (sing-box on Windows and
  /// Linux; it has no effect on macOS).
  final bool strictRoute;

  /// A copy with some fields replaced.
  TunOptions copyWith({int? mtu, TunStack? stack, bool? strictRoute}) =>
      TunOptions(
        mtu: mtu ?? this.mtu,
        stack: stack ?? this.stack,
        strictRoute: strictRoute ?? this.strictRoute,
      );

  /// Restores options written by [toJson].
  factory TunOptions.fromJson(Map<String, dynamic> json) => TunOptions(
    mtu: json['mtu'] as int? ?? 1500,
    stack: enumByName(TunStack.values, json['stack'], TunStack.mixed),
    strictRoute: json['strictRoute'] as bool? ?? true,
  );

  /// JSON form.
  Map<String, dynamic> toJson() => {
    'mtu': mtu,
    'stack': stack.name,
    'strictRoute': strictRoute,
  };
}

/// Several logical connections over one.
///
/// The two cores multiplex differently: a sing-box client needs a sing-box
/// server with multiplex on, an Xray client needs an Xray or V2Ray server.
class MuxOptions {
  /// Creates mux options; off by default.
  const MuxOptions({
    this.enabled = false,
    this.maxStreams = 8,
    this.protocol = 'h2mux',
    this.padding = false,
  });

  /// Whether to multiplex. Skipped where the profile cannot (XHTTP, QUIC-based
  /// protocols). Xray multiplexes VLESS and VMess only, and with the Vision
  /// flow only their UDP traffic.
  final bool enabled;

  /// Logical connections per real one.
  final int maxStreams;

  /// sing-box only: `h2mux`, `smux` or `yamux`.
  final String protocol;

  /// sing-box only: pad the streams.
  final bool padding;

  /// A copy with some fields replaced.
  MuxOptions copyWith({
    bool? enabled,
    int? maxStreams,
    String? protocol,
    bool? padding,
  }) => MuxOptions(
    enabled: enabled ?? this.enabled,
    maxStreams: maxStreams ?? this.maxStreams,
    protocol: protocol ?? this.protocol,
    padding: padding ?? this.padding,
  );

  /// Restores options written by [toJson].
  factory MuxOptions.fromJson(Map<String, dynamic> json) => MuxOptions(
    enabled: json['enabled'] as bool? ?? false,
    maxStreams: json['maxStreams'] as int? ?? 8,
    protocol: json['protocol'] as String? ?? 'h2mux',
    padding: json['padding'] as bool? ?? false,
  );

  /// JSON form.
  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    'maxStreams': maxStreams,
    'protocol': protocol,
    'padding': padding,
  };
}

/// Splitting the TLS handshake and sending decoy packets against DPI.
class FragmentOptions {
  /// Creates fragment options; off by default.
  const FragmentOptions({
    this.enabled = false,
    this.packets = 'tlshello',
    this.length = '50-100',
    this.delay = '10-20',
    this.noise = false,
    this.noiseLength = '10-20',
    this.noiseDelay = '10-16',
  });

  /// Split the TLS ClientHello. sing-box picks sizes and timing itself,
  /// ignores [packets], [length] and [delay], and cannot do it for REALITY.
  final bool enabled;

  /// Xray: `tlshello`, or a range of packets such as `1-3`.
  final String packets;

  /// Xray: fragment size range in bytes.
  final String length;

  /// Xray: delay range between fragments in milliseconds.
  final String delay;

  /// Xray: send random packets before the first UDP packet of UDP-based
  /// protocols (Hysteria2, WireGuard, mKCP). sing-box has no equivalent.
  final bool noise;

  /// Xray: noise packet size range in bytes.
  final String noiseLength;

  /// Xray: delay range after a noise packet in milliseconds.
  final String noiseDelay;

  /// A copy with some fields replaced.
  FragmentOptions copyWith({
    bool? enabled,
    String? packets,
    String? length,
    String? delay,
    bool? noise,
    String? noiseLength,
    String? noiseDelay,
  }) => FragmentOptions(
    enabled: enabled ?? this.enabled,
    packets: packets ?? this.packets,
    length: length ?? this.length,
    delay: delay ?? this.delay,
    noise: noise ?? this.noise,
    noiseLength: noiseLength ?? this.noiseLength,
    noiseDelay: noiseDelay ?? this.noiseDelay,
  );

  /// Restores options written by [toJson].
  factory FragmentOptions.fromJson(Map<String, dynamic> json) {
    const d = FragmentOptions();
    return FragmentOptions(
      enabled: json['enabled'] as bool? ?? d.enabled,
      packets: json['packets'] as String? ?? d.packets,
      length: json['length'] as String? ?? d.length,
      delay: json['delay'] as String? ?? d.delay,
      noise: json['noise'] as bool? ?? d.noise,
      noiseLength: json['noiseLength'] as String? ?? d.noiseLength,
      noiseDelay: json['noiseDelay'] as String? ?? d.noiseDelay,
    );
  }

  /// JSON form.
  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    'packets': packets,
    'length': length,
    'delay': delay,
    'noise': noise,
    'noiseLength': noiseLength,
    'noiseDelay': noiseDelay,
  };
}

/// Everything that shapes a generated core configuration, apart from the
/// profiles themselves.
class ConfigOptions {
  /// Creates options. The defaults give a working connection without any
  /// downloaded geo data.
  const ConfigOptions({
    this.logLevel = LogLevel.warning,
    this.socksPort = 2080,
    this.httpPort = 2081,
    this.allowLan = false,
    this.proxyUsername = '',
    this.proxyPassword = '',
    this.ipv6Mode = Ipv6Mode.disable,
    this.sniffing = true,
    this.sniffRouteOnly = false,
    this.dns = const DnsOptions(),
    this.routing = const RoutingOptions(),
    this.tun = const TunOptions(),
    this.mux = const MuxOptions(),
    this.fragment = const FragmentOptions(),
    this.connectionTestUrl = 'https://www.gstatic.com/generate_204',
    this.connectionTestInterval = const Duration(minutes: 10),
    this.systemProxy = true,
  });

  /// Core log verbosity.
  final LogLevel logLevel;

  /// Local SOCKS5 port. With sing-box this port also accepts HTTP proxy
  /// requests. 0 picks a free port for each connection.
  final int socksPort;

  /// Local HTTP proxy port (Xray only). 0 picks a free port.
  final int httpPort;

  /// Let other devices on the network use the local ports. Set
  /// [proxyUsername] and [proxyPassword] as well.
  final bool allowLan;

  /// User name required on the local ports; empty for none.
  final String proxyUsername;

  /// Password required on the local ports.
  final String proxyPassword;

  /// How IPv6 is used.
  final Ipv6Mode ipv6Mode;

  /// Read the destination name out of HTTP, TLS and QUIC traffic, so that
  /// domain rules also work for apps that connect by IP.
  final bool sniffing;

  /// Xray: use the sniffed name for routing only and keep the original
  /// destination address.
  final bool sniffRouteOnly;

  /// Name resolution.
  final DnsOptions dns;

  /// Routing presets and custom rules.
  final RoutingOptions routing;

  /// Tunnel device.
  final TunOptions tun;

  /// Multiplexing.
  final MuxOptions mux;

  /// TLS fragment and noise.
  final FragmentOptions fragment;

  /// URL fetched by delay tests and auto-select groups. sing-box groups need
  /// an `https` URL.
  final String connectionTestUrl;

  /// How often an auto-select group tests its members.
  final Duration connectionTestInterval;

  /// Desktop, proxy mode: point the operating system's proxy setting at the
  /// local port while connected.
  final bool systemProxy;

  /// Whether the local ports ask for a user name.
  bool get hasProxyAuth => proxyUsername.isNotEmpty;

  /// A copy with some fields replaced.
  ConfigOptions copyWith({
    LogLevel? logLevel,
    int? socksPort,
    int? httpPort,
    bool? allowLan,
    String? proxyUsername,
    String? proxyPassword,
    Ipv6Mode? ipv6Mode,
    bool? sniffing,
    bool? sniffRouteOnly,
    DnsOptions? dns,
    RoutingOptions? routing,
    TunOptions? tun,
    MuxOptions? mux,
    FragmentOptions? fragment,
    String? connectionTestUrl,
    Duration? connectionTestInterval,
    bool? systemProxy,
  }) => ConfigOptions(
    logLevel: logLevel ?? this.logLevel,
    socksPort: socksPort ?? this.socksPort,
    httpPort: httpPort ?? this.httpPort,
    allowLan: allowLan ?? this.allowLan,
    proxyUsername: proxyUsername ?? this.proxyUsername,
    proxyPassword: proxyPassword ?? this.proxyPassword,
    ipv6Mode: ipv6Mode ?? this.ipv6Mode,
    sniffing: sniffing ?? this.sniffing,
    sniffRouteOnly: sniffRouteOnly ?? this.sniffRouteOnly,
    dns: dns ?? this.dns,
    routing: routing ?? this.routing,
    tun: tun ?? this.tun,
    mux: mux ?? this.mux,
    fragment: fragment ?? this.fragment,
    connectionTestUrl: connectionTestUrl ?? this.connectionTestUrl,
    connectionTestInterval:
        connectionTestInterval ?? this.connectionTestInterval,
    systemProxy: systemProxy ?? this.systemProxy,
  );

  /// Restores options written by [toJson]. Missing keys take their defaults.
  factory ConfigOptions.fromJson(Map<String, dynamic> json) {
    const d = ConfigOptions();
    Map<String, dynamic> object(String key) =>
        Map<String, dynamic>.from(json[key] as Map? ?? const {});
    return ConfigOptions(
      logLevel: enumByName(LogLevel.values, json['logLevel'], d.logLevel),
      socksPort: json['socksPort'] as int? ?? d.socksPort,
      httpPort: json['httpPort'] as int? ?? d.httpPort,
      allowLan: json['allowLan'] as bool? ?? d.allowLan,
      proxyUsername: json['proxyUsername'] as String? ?? '',
      proxyPassword: json['proxyPassword'] as String? ?? '',
      ipv6Mode: enumByName(Ipv6Mode.values, json['ipv6Mode'], d.ipv6Mode),
      sniffing: json['sniffing'] as bool? ?? d.sniffing,
      sniffRouteOnly: json['sniffRouteOnly'] as bool? ?? d.sniffRouteOnly,
      dns: DnsOptions.fromJson(object('dns')),
      routing: RoutingOptions.fromJson(object('routing')),
      tun: TunOptions.fromJson(object('tun')),
      mux: MuxOptions.fromJson(object('mux')),
      fragment: FragmentOptions.fromJson(object('fragment')),
      connectionTestUrl:
          json['connectionTestUrl'] as String? ?? d.connectionTestUrl,
      connectionTestInterval: Duration(
        seconds:
            json['connectionTestInterval'] as int? ??
            d.connectionTestInterval.inSeconds,
      ),
      systemProxy: json['systemProxy'] as bool? ?? d.systemProxy,
    );
  }

  /// JSON form.
  Map<String, dynamic> toJson() => {
    'logLevel': logLevel.name,
    'socksPort': socksPort,
    'httpPort': httpPort,
    'allowLan': allowLan,
    'proxyUsername': proxyUsername,
    'proxyPassword': proxyPassword,
    'ipv6Mode': ipv6Mode.name,
    'sniffing': sniffing,
    'sniffRouteOnly': sniffRouteOnly,
    'dns': dns.toJson(),
    'routing': routing.toJson(),
    'tun': tun.toJson(),
    'mux': mux.toJson(),
    'fragment': fragment.toJson(),
    'connectionTestUrl': connectionTestUrl,
    'connectionTestInterval': connectionTestInterval.inSeconds,
    'systemProxy': systemProxy,
  };
}
