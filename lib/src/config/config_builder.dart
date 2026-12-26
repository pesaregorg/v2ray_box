import 'dart:convert';

import '../models/core_engine.dart';
import '../models/start_request.dart';
import 'config_common.dart';
import 'connection_spec.dart';
import 'raw_config.dart';
import 'singbox_config.dart';
import 'xray_config.dart';

/// Turns [spec] into what the platform runs.
StartRequest buildStartRequest(
  ConnectionSpec spec, {
  PerAppSpec perApp = const PerAppSpec(),
}) {
  final o = spec.options;
  final (:config, :localProxy, :stats) = _prepare(spec);
  return StartRequest(
    engine: spec.engine,
    mode: spec.mode,
    name: spec.name,
    config: jsonEncode(config),
    bridgeConfig:
        spec.isVpn && spec.isAndroid && spec.engine == CoreEngine.singbox
        ? jsonEncode(buildBridgeConfig(spec, localProxy))
        : null,
    tun: spec.isVpn
        ? TunSpec(
            mtu: o.tun.mtu,
            address4: tunAddress4,
            address6: usesIpv6(o) ? tunAddress6 : null,
            dnsServers: tunDnsServers(o),
            bypassLan: o.routing.bypassLan,
          )
        : null,
    perApp: perApp,
    stats: stats,
    localProxy: localProxy,
    session: jsonEncode(spec.toJson()),
  );
}

PreparedConfig _prepare(ConnectionSpec spec) {
  if (spec.rawConfig != null) return prepareRawConfig(spec);
  final lan = spec.options.allowLan;
  if (spec.engine == CoreEngine.xray) {
    return (
      config: buildXrayConfig(spec),
      localProxy: LocalProxySpec(
        socksPort: spec.socksPort,
        httpPort: spec.httpPort,
        listenLan: lan,
        setSystemProxy: spec.options.systemProxy,
        username: spec.options.proxyUsername,
        password: spec.options.proxyPassword,
      ),
      stats: StatsSpec(
        type: StatsSpec.typeXray,
        address: '127.0.0.1:${spec.statsPort}',
        outboundTags: spec.memberTags,
      ),
    );
  }
  return (
    config: buildSingboxConfig(spec),
    localProxy: LocalProxySpec(
      mixedPort: spec.socksPort,
      listenLan: lan,
      setSystemProxy: spec.options.systemProxy,
      username: spec.options.proxyUsername,
      password: spec.options.proxyPassword,
    ),
    stats: StatsSpec(
      type: StatsSpec.typeClash,
      address: '127.0.0.1:${spec.statsPort}',
      secret: spec.secret,
    ),
  );
}

/// Android: an Xray that reads the TUN device and hands everything to
/// sing-box's local port, because a child process cannot receive the device.
Map<String, dynamic> buildBridgeConfig(
  ConnectionSpec spec,
  LocalProxySpec localProxy,
) {
  final o = spec.options;
  return {
    'log': xrayLog(o.logLevel),
    'inbounds': [
      {
        'tag': 'tun-in',
        'protocol': 'tun',
        'settings': {'name': androidTunName, 'mtu': o.tun.mtu},
      },
    ],
    'outbounds': [
      {
        'tag': 'proxy',
        'protocol': 'socks',
        'settings': {
          'address': '127.0.0.1',
          'port': localProxy.anySocksPort,
          if (localProxy.username.isNotEmpty) ...{
            'user': localProxy.username,
            'pass': localProxy.password,
          },
        },
      },
    ],
  };
}
