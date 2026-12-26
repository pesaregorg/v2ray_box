import 'core_engine.dart';
import 'vpn_status.dart';

/// Everything the native side needs to start a connection.
///
/// The Dart layer builds the core configuration; the native side runs it
/// without rewriting it (see `doc/dev/CONTRACT.md`).
class StartRequest {
  /// Creates a start request.
  const StartRequest({
    required this.engine,
    required this.mode,
    required this.config,
    this.name = '',
    this.bridgeConfig,
    this.tun,
    this.perApp = const PerAppSpec(),
    this.stats,
    this.localProxy = const LocalProxySpec(),
    this.session = '',
  });

  /// The core that runs [config].
  final CoreEngine engine;

  /// A system-wide tunnel, or local proxy ports only.
  final VpnMode mode;

  /// Profile name shown in the notification or the system VPN list.
  final String name;

  /// Complete configuration for [engine], as JSON text.
  final String config;

  /// Android, sing-box, VPN mode only: an Xray configuration that reads the
  /// TUN device and forwards to sing-box's local SOCKS inbound.
  final String? bridgeConfig;

  /// The tunnel interface to create. Null in proxy mode.
  final TunSpec? tun;

  /// Android only.
  final PerAppSpec perApp;

  /// Where the native side reads traffic counters. Null disables stats.
  final StatsSpec? stats;

  /// The local ports that [config] opens, for the platform's own use.
  final LocalProxySpec localProxy;

  /// Opaque text owned by the Dart layer. The native side stores it and
  /// returns it from `get_session`, so a restarted Flutter engine can pick up
  /// a connection that is still running.
  final String session;

  /// The method-channel form of this request.
  Map<String, Object?> toMap() => {
    'engine': engine.value,
    'mode': mode.value,
    'name': name,
    'config': config,
    'bridgeConfig': bridgeConfig,
    'tun': tun?.toMap(),
    'perApp': perApp.toMap(),
    'stats': stats?.toMap(),
    'localProxy': localProxy.toMap(),
    'session': session,
  };
}

/// The tunnel interface the native side creates in VPN mode.
class TunSpec {
  /// Creates a tunnel description.
  const TunSpec({
    this.mtu = 1500,
    this.address4 = '172.19.0.1/30',
    this.address6,
    this.dnsServers = const ['1.1.1.1'],
    this.bypassLan = true,
  });

  /// Maximum transmission unit of the interface.
  final int mtu;

  /// Interface address in CIDR form.
  final String address4;

  /// IPv6 interface address in CIDR form, or null when IPv6 is switched off.
  /// A platform may still route IPv6 into the tunnel then, so that it cannot
  /// leak around it (iOS does); the configuration refuses it in that case.
  final String? address6;

  /// DNS servers announced to the system for the tunnel.
  final List<String> dnsServers;

  /// Keep private address ranges outside the tunnel.
  final bool bypassLan;

  /// The method-channel form of this description.
  Map<String, Object?> toMap() => {
    'mtu': mtu,
    'address4': address4,
    'address6': address6,
    'dnsServers': dnsServers,
    'bypassLan': bypassLan,
  };
}

/// Per-app proxy selection (Android).
class PerAppSpec {
  /// Creates a per-app selection; [PerAppProxyMode.off] sends every app through the tunnel.
  const PerAppSpec({this.mode = PerAppProxyMode.off, this.packages = const []});

  /// Whether [packages] are the only apps inside the tunnel or the apps kept out of it.
  final PerAppProxyMode mode;

  /// Android package names.
  final List<String> packages;

  /// The method-channel form of this selection.
  Map<String, Object?> toMap() => {'mode': mode.value, 'packages': packages};
}

/// The endpoint that exposes the running core's traffic counters.
class StatsSpec {
  /// Creates the description of a stats endpoint.
  const StatsSpec({
    required this.type,
    required this.address,
    this.secret,
    this.outboundTags = const ['proxy'],
  });

  /// `clash`: sing-box Clash API. `xray`: Xray metrics (`/debug/vars`).
  final String type;

  /// `host:port` on loopback.
  final String address;

  /// Clash API bearer secret.
  final String? secret;

  /// Xray only: outbound tags whose counters are summed.
  final List<String> outboundTags;

  /// The value of [type] for sing-box.
  static const typeClash = 'clash';

  /// The value of [type] for Xray.
  static const typeXray = 'xray';

  /// The method-channel form of this description.
  Map<String, Object?> toMap() => {
    'type': type,
    'address': address,
    'secret': secret,
    'outboundTags': outboundTags,
  };
}

/// Local inbound ports opened by the configuration; 0 means not opened.
class LocalProxySpec {
  /// Creates the list of local ports; all closed by default.
  const LocalProxySpec({
    this.socksPort = 0,
    this.httpPort = 0,
    this.mixedPort = 0,
    this.listenLan = false,
    this.setSystemProxy = false,
    this.username = '',
    this.password = '',
  });

  /// SOCKS5 inbound.
  final int socksPort;

  /// HTTP proxy inbound.
  final int httpPort;

  /// sing-box mixed (SOCKS + HTTP) inbound.
  final int mixedPort;

  /// Inbounds listen on all interfaces instead of loopback.
  final bool listenLan;

  /// Desktop, proxy mode: point the operating system proxy at these ports
  /// while connected and restore the previous setting afterwards.
  final bool setSystemProxy;

  /// User name the local ports require; empty when they are open.
  final String username;

  /// Password that goes with [username].
  final String password;

  /// A port that accepts HTTP proxy requests, or 0.
  int get anyHttpPort => httpPort != 0 ? httpPort : mixedPort;

  /// A port that accepts SOCKS5, or 0.
  int get anySocksPort => socksPort != 0 ? socksPort : mixedPort;

  /// The method-channel form of this list.
  Map<String, Object?> toMap() => {
    'socksPort': socksPort,
    'httpPort': httpPort,
    'mixedPort': mixedPort,
    'listenLan': listenLan,
    'setSystemProxy': setSystemProxy,
    'username': username,
    'password': password,
  };
}
