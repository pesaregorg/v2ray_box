// Development only: exposes the platform boundary over HTTP so that a script
// on the host can drive it. See scripts/android/e2e.py.
//
//   flutter run -t lib/dev/android_harness.dart
//   adb forward tcp:9999 tcp:9999
//   curl localhost:9999/status -d '{}'
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:v2ray_box/v2ray_box.dart';

final _platform = V2rayBoxPlatform.instance;
final _engineId = DateTime.now().microsecondsSinceEpoch;
final _events = <Map<String, Object?>>[];

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  void record(String type, Object? data) => _events.add({
    'at': DateTime.now().millisecondsSinceEpoch,
    'type': type,
    'data': data,
  });
  _platform.watchStatus().listen((s) => record('status', s.name));
  _platform.watchStats().listen(
    (s) => record('stats', [
      s.uplink,
      s.downlink,
      s.uplinkTotal,
      s.downlinkTotal,
      s.connectionsIn,
    ]),
  );
  _platform.watchAlerts().listen((a) => record('alert', [a.type, a.message]));
  _platform.watchLogs().listen(
    (l) => record('log', l.cleared ? '<cleared>' : l.message),
  );
  runApp(
    const MaterialApp(
      home: Scaffold(body: Center(child: Text('harness'))),
    ),
  );

  HttpServer? server;
  while (server == null) {
    try {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 9999);
    } on SocketException {
      // The previous engine of this process still holds the port.
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
  }
  await for (final request in server) {
    unawaited(_serve(request));
  }
}

Future<void> _serve(HttpRequest request) async {
  Object? reply;
  try {
    final body = await utf8.decodeStream(request);
    reply = {
      'ok': await _run(
        request.uri.path.substring(1),
        body.isEmpty ? {} : jsonDecode(body) as Map<String, dynamic>,
      ),
    };
  } on V2rayBoxException catch (e) {
    reply = {'code': e.code, 'message': e.message};
  } catch (e) {
    reply = {'code': 'harness', 'message': '$e'};
  }
  request.response.write(jsonEncode(reply));
  await request.response.close();
}

Future<Object?> _run(String command, Map<String, dynamic> a) async {
  CoreEngine engine() => CoreEngine.fromString(a['engine'] as String?);
  switch (command) {
    case 'setup':
      await _platform.setup(
        PlatformSetup(
          notification: NotificationOptions(title: a['title'] as String?),
          android: AndroidOptions(
            startOnBoot: a['startOnBoot'] == true,
            quickSettingsTile: a['quickSettingsTile'] == true,
            askNotificationPermission: a['askNotifications'] == true,
          ),
        ),
      );
    case 'start':
      await _platform.start(_request(a));
    case 'stop':
      await _platform.stop();
    case 'status':
      return (await _platform.getStatus()).name;
    case 'session':
      return _platform.getSession();
    case 'permission':
      return _platform.checkVpnPermission();
    case 'request_permission':
      return _platform.requestVpnPermission();
    case 'start_aux':
      return _platform.startAuxCore(engine(), a['config'] as String);
    case 'stop_aux':
      await _platform.stopAuxCore(a['handle'] as int);
    case 'validate':
      return _platform.validateConfig(engine(), a['config'] as String);
    case 'info':
      return (await _platform.getCoreInfo()).toMap();
    case 'data_dir':
      return _platform.getDataDirectory();
    case 'traffic':
      final t = await _platform.getTotalTraffic();
      return [t.upload, t.download];
    case 'reset_traffic':
      await _platform.resetTotalTraffic();
    case 'logs':
      return _platform.getLogs();
    case 'clear_logs':
      await _platform.clearLogs();
    case 'apps':
      return [
        for (final app in await _platform.getInstalledApps()) app.toJson(),
      ];
    case 'icon':
      return _platform.getAppIcon(a['package'] as String);
    case 'read':
      return _platform.readSetting(a['key'] as String);
    case 'write':
      await _platform.writeSetting(a['key'] as String, a['value'] as String?);
    case 'engine_id':
      return _engineId;
    case 'events':
      final copy = [..._events];
      _events.clear();
      return copy;
    case 'fetch': // An HTTP request from the app, through a local HTTP proxy.
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 8)
        ..findProxy = (_) =>
            a['proxy'] == null ? 'DIRECT' : 'PROXY ${a['proxy']}';
      try {
        final watch = Stopwatch()..start();
        final response = await (await client.getUrl(
          Uri.parse(a['url'] as String),
        )).close();
        final body = await utf8.decodeStream(response);
        return [response.statusCode, body, watch.elapsedMilliseconds];
      } finally {
        client.close(force: true);
      }
    default:
      throw ArgumentError(command);
  }
  return null;
}

StartRequest _request(Map<String, dynamic> a) {
  final tun = a['tun'] as Map<String, dynamic>?;
  final perApp = a['perApp'] as Map<String, dynamic>? ?? const {};
  final stats = a['stats'] as Map<String, dynamic>?;
  final ports = a['localProxy'] as Map<String, dynamic>? ?? const {};
  return StartRequest(
    engine: CoreEngine.fromString(a['engine'] as String?),
    mode: VpnMode.fromString(a['mode'] as String?),
    name: a['name'] as String? ?? '',
    config: a['config'] as String,
    bridgeConfig: a['bridgeConfig'] as String?,
    tun: tun == null
        ? null
        : TunSpec(
            address6: tun['address6'] as String?,
            bypassLan: tun['bypassLan'] as bool? ?? true,
          ),
    perApp: PerAppSpec(
      mode: PerAppProxyMode.fromString(perApp['mode'] as String?),
      packages: [...?perApp['packages'] as List?],
    ),
    stats: stats == null
        ? null
        : StatsSpec(
            type: stats['type'] as String,
            address: stats['address'] as String,
            secret: stats['secret'] as String?,
          ),
    localProxy: LocalProxySpec(
      socksPort: ports['socksPort'] as int? ?? 0,
      httpPort: ports['httpPort'] as int? ?? 0,
      mixedPort: ports['mixedPort'] as int? ?? 0,
    ),
    session: a['session'] as String? ?? '',
  );
}
