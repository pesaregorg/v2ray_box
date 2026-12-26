// ignore_for_file: avoid_print
// Checks the desktop platform inside a built app, without any interface:
//
//   flutter build macos --debug -t lib/dev/desktop_harness.dart
//   build/macos/Build/Products/Debug/v2ray_box_example.app/Contents/MacOS/v2ray_box_example
//
// HARNESS=hold stays connected, to try what quitting or killing the app does.
// HARNESS_SYSTEM_PROXY=1 also sets the system proxy.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:v2ray_box/v2ray_box.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SizedBox());
  final environment = Platform.environment;
  final systemProxy = environment['HARNESS_SYSTEM_PROXY'] == '1';
  var failed = false;
  try {
    final box = V2rayBox();
    await box.initialize(
      options: ConfigOptions(
        socksPort: 0,
        httpPort: 0,
        systemProxy: systemProxy,
      ),
    );
    await box.setServiceMode(VpnMode.proxy);
    final info = await box.getCoreInfo();
    print('cores: ${jsonEncode(info.toMap())}');
    print('geo installed: ${await box.geoAssets.isInstalled()}');
    box.watchStatus().listen((s) => print('status: ${s.name}'));
    box.watchAlerts().listen((a) => print('alert: $a'));

    final site = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    site.listen((request) {
      request.response.write('hello');
      request.response.close();
    });
    for (final engine in CoreEngine.values) {
      await box.connectWithJson(
        engine == CoreEngine.xray
            ? '{"outbounds": [{"tag": "proxy", "protocol": "freedom", '
                  '"settings": {"firewall": [{"action": "allow"}]}}]}'
            : '{"outbounds": [{"type": "direct", "tag": "proxy"}]}',
        engine: engine,
      );
      await box
          .watchStatus()
          .firstWhere((s) => s == VpnStatus.started)
          .timeout(const Duration(seconds: 20));
      final config = jsonDecode(await box.getActiveConfig()) as Map;
      final inbound = (config['inbounds'] as List).last as Map;
      final port = inbound['port'] ?? inbound['listen_port'];
      final client = HttpClient()..findProxy = (_) => 'PROXY 127.0.0.1:$port';
      final response = await (await client.get(
        '127.0.0.1',
        site.port,
        '/',
      )).close();
      print(
        '${engine.value}: ${await response.transform(utf8.decoder).join()}',
      );
      client.close();
      if (environment['HARNESS'] == 'hold') {
        print('holding');

        await Future<void>.delayed(const Duration(minutes: 5));
      }
      await box.disconnect();
    }
  } on Object catch (e, stack) {
    failed = true;
    print('failed: $e\n$stack');
  }
  print(failed ? 'HARNESS FAILED' : 'HARNESS PASSED');

  exit(failed ? 1 : 0);
}
