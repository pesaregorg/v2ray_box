// Temporary harness for the native side: drives V2rayBoxPlatform directly with
// hand-written configs. Run with `flutter run -t lib/dev/platform_harness.dart`.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:v2ray_box/v2ray_box.dart';

void main() => runApp(const MaterialApp(home: Harness()));

/// The configs by name, so that the desktop cores can check them.
Map<String, String> harnessConfigs() => {
  for (final mode in VpnMode.values) ...{
    'xray-${mode.value}': _xray(mode),
    'singbox-${mode.value}': _singbox(mode),
  },
};

final _platform = V2rayBoxPlatform.instance;

// A direct outbound proves the tunnel itself; edit it to test a server.
String _xray(VpnMode mode) => jsonEncode({
  'log': {'loglevel': 'info'},
  'env': {'libxray.conntrack': 'true'},
  'stats': <String, Object>{},
  'metrics': {'listen': '127.0.0.1:49227'},
  'policy': {
    'system': {'statsOutboundUplink': true, 'statsOutboundDownlink': true},
  },
  'dns': {
    'servers': ['1.1.1.1'],
  },
  'inbounds': [
    if (mode == VpnMode.vpn)
      {
        'tag': 'tun-in',
        'protocol': 'tun',
        'settings': {'mtu': 1500},
        'sniffing': {
          'enabled': true,
          'destOverride': ['http', 'tls', 'quic'],
        },
      },
    {
      'tag': 'http-in',
      'protocol': 'http',
      'listen': '127.0.0.1',
      'port': 21809,
    },
  ],
  'outbounds': [
    {'tag': 'proxy', 'protocol': 'freedom'},
    {'tag': 'dns-out', 'protocol': 'dns'},
  ],
  'routing': {
    'rules': [
      {
        'inboundTag': ['tun-in'],
        'port': '53',
        'outboundTag': 'dns-out',
      },
    ],
  },
});

String _singbox(VpnMode mode) => jsonEncode({
  'log': {'level': 'info'},
  'dns': {
    'servers': [
      {'type': 'udp', 'tag': 'direct', 'server': '1.1.1.1'},
    ],
  },
  'inbounds': [
    if (mode == VpnMode.vpn)
      {
        'type': 'tun',
        'tag': 'tun-in',
        'address': ['172.19.0.1/30'],
        'mtu': 1500,
        'auto_route': true,
        'strict_route': true,
      },
    {
      'type': 'mixed',
      'tag': 'mixed-in',
      'listen': '127.0.0.1',
      'listen_port': 21808,
    },
  ],
  'outbounds': [
    {'type': 'direct', 'tag': 'proxy'},
  ],
  'route': {
    'auto_detect_interface': true,
    'default_domain_resolver': 'direct',
    'rules': [
      {'action': 'sniff'},
      {'protocol': 'dns', 'action': 'hijack-dns'},
    ],
  },
});

const _auxConfig =
    '{"inbounds":[{"type":"mixed","tag":"test-in-0","listen":"127.0.0.1","listen_port":21900}],'
    '"outbounds":[{"type":"direct","tag":"test-out-0"}],"route":{"auto_detect_interface":true}}';

class Harness extends StatefulWidget {
  const Harness({super.key});

  @override
  State<Harness> createState() => _HarnessState();
}

class _HarnessState extends State<Harness> {
  final _lines = <String>[];
  final _subscriptions = <StreamSubscription<Object?>>[];
  var _killSwitch = false;
  var _onDemand = false;

  @override
  void initState() {
    super.initState();
    _subscriptions.addAll([
      _platform.watchStatus().listen((e) => _log('status: ${e.name}')),
      _platform.watchAlerts().listen((e) => _log('$e')),
      _platform.watchLogs().listen((e) => _log('log: $e')),
      _platform.watchStats().listen(
        (e) => _log(
          'stats: up ${e.uplink} down ${e.downlink} total ${e.uplinkTotal}/${e.downlinkTotal}',
        ),
      ),
    ]);
    _probe();
  }

  /// Everything that needs no VPN, so that a simulator run shows it unattended.
  Future<void> _probe() async {
    await _run('setup', _setup);
    await _run('queries', _queries);
    await _run('aux', _aux);
    // --dart-define=START=true shows how a start fails without a real device.
    if (const bool.fromEnvironment('START')) {
      await _run('start', () => _start(CoreEngine.xray, VpnMode.vpn));
      await _run('permission', _platform.requestVpnPermission);
      await _run('stop', _platform.stop);
    }
  }

  @override
  void dispose() {
    for (final s in _subscriptions) {
      s.cancel();
    }
    super.dispose();
  }

  void _log(String line) {
    debugPrint('[harness] $line');
    if (mounted) setState(() => _lines.insert(0, line));
  }

  Future<void> _run(String name, Future<Object?> Function() body) async {
    try {
      _log('$name -> ${await body()}');
    } catch (e) {
      _log('$name failed: $e');
    }
  }

  Future<void> _setup() => _platform.setup(
    PlatformSetup(
      ios: IosOptions(killSwitch: _killSwitch, onDemand: _onDemand),
    ),
  );

  Future<void> _start(CoreEngine engine, VpnMode mode) => _platform.start(
    StartRequest(
      engine: engine,
      mode: mode,
      name: 'Harness',
      config: engine == CoreEngine.xray ? _xray(mode) : _singbox(mode),
      tun: mode == VpnMode.vpn ? const TunSpec() : null,
      stats: engine == CoreEngine.xray
          ? const StatsSpec(
              type: StatsSpec.typeXray,
              address: '127.0.0.1:49227',
            )
          : null,
      session: 'harness ${engine.value} ${mode.value}',
    ),
  );

  Future<Object?> _queries() async {
    final info = await _platform.getCoreInfo();
    await _platform.writeSetting('probe', 'ok');
    final total = await _platform.getTotalTraffic();
    return {
      'info': info.toMap(),
      'status': (await _platform.getStatus()).name,
      'session': await _platform.getSession(),
      'permission': await _platform.checkVpnPermission(),
      'data dir': await _platform.getDataDirectory(),
      'setting': await _platform.readSetting('probe'),
      'total': '${total.upload}/${total.download}',
      'logs': (await _platform.getLogs()).length,
      'apps': (await _platform.getInstalledApps()).length,
    };
  }

  Future<Object?> _aux() async {
    final invalid = await _platform.validateConfig(
      CoreEngine.singbox,
      '{"x":1}',
    );
    final valid = await _platform.validateConfig(
      CoreEngine.singbox,
      _auxConfig,
    );
    final handle = await _platform.startAuxCore(CoreEngine.singbox, _auxConfig);
    // Through the default-interface monitor to a real server.
    final client = HttpClient()..findProxy = (_) => 'PROXY 127.0.0.1:21900';
    String fetched;
    try {
      final request = await client
          .getUrl(Uri.parse('http://1.1.1.1/cdn-cgi/trace'))
          .timeout(const Duration(seconds: 10));
      fetched = '${(await request.close()).statusCode}';
    } catch (e) {
      fetched = '$e';
    }
    client.close(force: true);
    String second;
    try {
      await _platform.startAuxCore(CoreEngine.singbox, _auxConfig);
      second = 'accepted';
    } on V2rayBoxException catch (e) {
      second = e.code;
    }
    await _platform.stopAuxCore(handle);
    return {
      'invalid': invalid,
      'valid': valid,
      'handle': handle,
      'second': second,
      'fetched': fetched,
    };
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          Wrap(
            spacing: 8,
            children: [
              for (final engine in CoreEngine.values)
                for (final mode in VpnMode.values)
                  FilledButton(
                    onPressed: () => _run('start', () => _start(engine, mode)),
                    child: Text('${engine.value} ${mode.value}'),
                  ),
              OutlinedButton(
                onPressed: () => _run('stop', _platform.stop),
                child: const Text('stop'),
              ),
              OutlinedButton(
                onPressed: () =>
                    _run('permission', _platform.requestVpnPermission),
                child: const Text('permission'),
              ),
              OutlinedButton(
                onPressed: () => _run('queries', _queries),
                child: const Text('queries'),
              ),
              OutlinedButton(
                onPressed: () => _run('aux', _aux),
                child: const Text('aux'),
              ),
              FilterChip(
                label: const Text('kill switch'),
                selected: _killSwitch,
                onSelected: (v) {
                  _killSwitch = v;
                  _run('setup', _setup);
                },
              ),
              FilterChip(
                label: const Text('on demand'),
                selected: _onDemand,
                onSelected: (v) {
                  _onDemand = v;
                  _run('setup', _setup);
                },
              ),
            ],
          ),
          Expanded(
            child: ListView(children: [for (final l in _lines) Text(l)]),
          ),
        ],
      ),
    ),
  );
}
