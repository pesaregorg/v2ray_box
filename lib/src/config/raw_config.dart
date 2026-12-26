import 'dart:convert';

import '../models/core_engine.dart';
import '../models/start_request.dart';
import '../models/v2ray_box_exception.dart';
import 'connection_spec.dart';
import 'singbox_config.dart';
import 'xray_config.dart';

/// A configuration with what the platform needs to know about it.
typedef PreparedConfig = ({
  Map<String, dynamic> config,
  LocalProxySpec localProxy,
  StatsSpec stats,
});

/// Guesses which core [json] was written for; null when nothing tells.
CoreEngine? detectEngine(Map<String, dynamic> json) {
  final nodes = [
    for (final key in ['outbounds', 'inbounds', 'endpoints'])
      ...?(json[key] as List?)?.whereType<Map<Object?, Object?>>(),
  ];
  if (nodes.any((n) => n['protocol'] is String)) return CoreEngine.xray;
  if (nodes.any((n) => n['type'] is String)) return CoreEngine.singbox;
  return null;
}

/// Parses a configuration written by hand. Throws [V2rayBoxException].
Map<String, dynamic> decodeConfig(String text) {
  try {
    if (jsonDecode(text) case final Map<String, dynamic> json) return json;
  } on FormatException catch (e) {
    throw V2rayBoxException(
      V2rayBoxErrorCode.invalidConfig,
      'Not valid JSON: ${e.message}',
    );
  }
  throw const V2rayBoxException(
    V2rayBoxErrorCode.invalidConfig,
    'Not a JSON object',
  );
}

/// The app's own configuration plus the parts a connection cannot work
/// without: a tunnel inbound in VPN mode, a local port and a stats endpoint.
/// Only missing parts are added; nothing the app wrote is changed, except that
/// Android drops sing-box's TUN inbound, which a child process cannot open.
PreparedConfig prepareRawConfig(ConnectionSpec spec) {
  final config = decodeConfig(spec.rawConfig!);
  return spec.engine == CoreEngine.xray
      ? _prepareXray(config, spec)
      : _prepareSingbox(config, spec);
}

List<dynamic> _list(Map<String, dynamic> json, String key) =>
    json[key] = [...?(json[key] as List?)];

Map<String, dynamic> _object(Map<String, dynamic> json, String key) =>
    json[key] = {...?(json[key] as Map?)?.cast<String, dynamic>()};

int _port(List<dynamic> inbounds, String typeKey, String type, String portKey) {
  for (final inbound in inbounds.whereType<Map<Object?, Object?>>()) {
    if (inbound[typeKey] != type) continue;
    final port = int.tryParse('${inbound[portKey]}');
    if (port != null) return port;
  }
  return 0;
}

/// The local ports of a prepared configuration. The login of the options
/// guards only a port this package added ([ours]); an inbound the app wrote
/// keeps what it says itself, and nothing here knows its login.
LocalProxySpec _localProxy(
  ConnectionSpec spec,
  int Function(String type) port, {
  required bool ours,
}) => LocalProxySpec(
  socksPort: port('socks'),
  httpPort: port('http'),
  mixedPort: port('mixed'),
  listenLan: spec.options.allowLan,
  setSystemProxy: spec.options.systemProxy,
  username: ours ? spec.options.proxyUsername : '',
  password: ours ? spec.options.proxyPassword : '',
);

PreparedConfig _prepareXray(Map<String, dynamic> config, ConnectionSpec spec) {
  final inbounds = _list(config, 'inbounds');
  int port(String type) => _port(inbounds, 'protocol', type, 'port');
  final ours = port('socks') == 0 && port('http') == 0 && port('mixed') == 0;
  if (ours) inbounds.addAll(xrayLocalInbounds(spec));
  if (spec.isVpn) {
    final tuns = inbounds
        .whereType<Map<String, dynamic>>()
        .where((i) => i['protocol'] == 'tun')
        .toList();
    if (tuns.isEmpty) inbounds.insert(0, xrayTunInbound(spec));
    if (spec.isAndroid) {
      for (final tun in tuns) {
        _object(tun, 'settings').putIfAbsent('name', () => androidTunName);
      }
    }
  }
  config['env'] = {...xrayEnvironment(spec), ...?(config['env'] as Map?)};

  final defaults = xrayStats(spec.statsPort);
  config['stats'] ??= defaults['stats'];
  final system = _object(_object(config, 'policy'), 'system');
  system.addAll((defaults['policy'] as Map)['system'] as Map<String, dynamic>);
  final metrics = _object(config, 'metrics');
  final address =
      (metrics['listen'] ??= '127.0.0.1:${spec.statsPort}') as String;

  // Counters are kept per tag, so a proxy without one needs it.
  final outbounds = _list(config, 'outbounds');
  final tags = <String>[];
  for (final (i, outbound) in outbounds.indexed) {
    if (outbound is! Map ||
        const {
          'freedom',
          'direct',
          'blackhole',
          'block',
          'dns',
          'loopback',
        }.contains(outbound['protocol'])) {
      continue;
    }
    final tag = outbound['tag'] as String? ?? '';
    if (tag.isEmpty) outbound['tag'] = 'proxy-untagged-$i';
    tags.add(outbound['tag'] as String);
  }
  return (
    config: config,
    localProxy: _localProxy(spec, port, ours: ours),
    stats: StatsSpec(
      type: StatsSpec.typeXray,
      address: address,
      outboundTags: tags,
    ),
  );
}

PreparedConfig _prepareSingbox(
  Map<String, dynamic> config,
  ConnectionSpec spec,
) {
  final inbounds = _list(config, 'inbounds');
  if (spec.isAndroid) {
    inbounds.removeWhere((i) => i is Map && i['type'] == 'tun');
  }
  int port(String type) => _port(inbounds, 'type', type, 'listen_port');
  final needsSocks = spec.isAndroid && spec.isVpn && port('socks') == 0;
  final ours =
      port('mixed') == 0 &&
      (needsSocks || (port('socks') == 0 && port('http') == 0));
  if (ours) inbounds.add(singboxMixedInbound(spec));
  if (spec.isVpn &&
      !spec.isAndroid &&
      !inbounds.any((i) => i is Map && i['type'] == 'tun')) {
    inbounds.insert(0, singboxTunInbound(spec));
    _object(config, 'route').putIfAbsent('auto_detect_interface', () => true);
  }
  final clash = _object(_object(config, 'experimental'), 'clash_api');
  if ((clash['external_controller'] as String? ?? '').isEmpty) {
    clash.addAll(singboxClashApi(spec)['clash_api'] as Map<String, dynamic>);
  }
  return (
    config: config,
    localProxy: _localProxy(spec, port, ours: ours),
    stats: StatsSpec(
      type: StatsSpec.typeClash,
      address: clash['external_controller'] as String,
      secret: clash['secret'] as String? ?? '',
    ),
  );
}
