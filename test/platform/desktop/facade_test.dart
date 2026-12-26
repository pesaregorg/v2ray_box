/// The public API on the desktop platform and the real cores, in proxy mode.
@Timeout(Duration(minutes: 3))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:v2ray_box/v2ray_box.dart';

import '../../cores/cores.dart';
import 'host.dart';

const uuid = 'b831381d-6324-4d53-ad4f-8cda48b30811';

void main() {
  late Directory temp;
  late V2rayBox box;
  late List<VpnStatus> statuses;
  late List<VpnAlert> alerts;

  final desktop = DesktopOptions(
    coreDirectory: File(corePath(CoreEngine.xray)).parent.path,
  );
  DesktopOptions options() => DesktopOptions(
    coreDirectory: desktop.coreDirectory,
    dataDirectory: temp.path,
  );
  const config = ConfigOptions(
    socksPort: 0,
    httpPort: 0,
    systemProxy: false,
    connectionTestUrl: 'http://${TestSite.host}/',
  );

  Future<void> until(FutureOr<bool> Function() condition) async {
    for (var i = 0; i < 200; i++) {
      if (await condition()) return;
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    fail('timed out; $statuses $alerts\n${(await box.getLogs()).join('\n')}');
  }

  Future<V2rayBox> open({ConfigOptions? options_ = config}) async {
    final box = V2rayBox.forPlatform(V2rayBoxDesktop());
    await box.initialize(desktop: options(), options: options_);
    await box.setServiceMode(VpnMode.proxy);
    return box;
  }

  setUp(() async {
    debugDefaultTargetPlatformOverride = hostPlatform;
    temp = await Directory.systemTemp.createTemp('v2ray_box desktop');
    statuses = [];
    alerts = [];
    box = await open();
    box.watchStatus().listen(statuses.add);
    box.watchAlerts().listen(alerts.add);
  });
  tearDown(() async {
    await box.disconnect();
    debugDefaultTargetPlatformOverride = null;
    await temp.delete(recursive: true);
  });

  /// Pids of cores of this test, found by their working files.
  Future<int> corePid([String name = 'core']) async => int.parse(
    (await File('${temp.path}/run/$pid/$name.pid').readAsString()).trim(),
  );
  Future<int> localPort() async {
    final json = jsonDecode(await box.getActiveConfig()) as Map;
    final inbounds = (json['inbounds'] as List).cast<Map>();
    return inbounds.last['port'] as int? ?? inbounds.last['listen_port'] as int;
  }

  Future<void> upload(int port, int size) async {
    final client = HttpClient()..findProxy = (_) => 'PROXY 127.0.0.1:$port';
    final request = await client.postUrl(Uri.http(TestSite.host, '/'));
    request.add(Uint8List(size));
    await (await request.close()).drain<void>();
    client.close();
  }

  test('without cores', () async {
    final bare = V2rayBoxDesktop();
    await bare.setup(
      PlatformSetup(desktop: DesktopOptions(dataDirectory: '${temp.path}/b')),
    );
    final info = await bare.getCoreInfo();
    expect(info.xray.available, isFalse);
    expect(info.capabilities, isEmpty);
    await expectLater(
      bare.start(
        const StartRequest(
          engine: CoreEngine.xray,
          mode: VpnMode.proxy,
          config: '{}',
        ),
      ),
      throwsA(
        isA<V2rayBoxException>().having(
          (e) => e.code,
          'code',
          V2rayBoxErrorCode.coreMissing,
        ),
      ),
    );
    expect(await bare.getStatus(), VpnStatus.stopped);
  });

  test('settings survive, damaged ones do not matter', () async {
    await box.setCoreEngine(CoreEngine.singbox);
    expect(
      (await (await open(options_: null)).getCoreEngine()),
      CoreEngine.singbox,
    );
    if (!Platform.isWindows) {
      final mode = (await File('${temp.path}/settings.json').stat());
      expect(mode.modeString(), 'rw-------');
    }
    await File('${temp.path}/settings.json').writeAsString('{"settings": ');
    expect(
      (await (await open(options_: null)).getCoreEngine()),
      CoreEngine.xray,
    );
  });

  test('a system proxy with a password is refused', () async {
    if (coresMissing != null) return;
    await box.setConfigOptions(
      config.copyWith(
        systemProxy: true,
        proxyUsername: 'u',
        proxyPassword: 'p',
      ),
    );
    await expectLater(
      box.connect('socks://127.0.0.1:1'),
      throwsA(
        isA<V2rayBoxException>().having(
          (e) => e.message,
          'message',
          contains('password'),
        ),
      ),
    );
    expect(await box.getStatus(), VpnStatus.stopped);
  });

  group('real cores', skip: coresMissing, () {
    late TestSite site;
    late RunningCore server;
    late String link;

    setUp(() async {
      site = await TestSite.start();
      final port = await freePort();
      server = await RunningCore.start(
        CoreEngine.singbox,
        singboxServer([
          {
            'type': 'vless',
            'listen': '127.0.0.1',
            'listen_port': port,
            'users': [
              {'uuid': uuid},
            ],
          },
        ], site),
        waitFor: [port],
      );
      link = 'vless://$uuid@127.0.0.1:$port#server';
    });
    tearDown(() async {
      await server.stop();
      await site.stop();
    });

    test('core info', () async {
      final info = await box.getCoreInfo();
      expect(info.xray.version, startsWith('26.'));
      expect(info.singbox.available, isTrue);
      expect(
        info.capabilities,
        containsAll([
          PlatformCapability.proxy,
          PlatformCapability.vpn,
          PlatformCapability.auxXray,
          PlatformCapability.auxSingbox,
        ]),
      );
    });

    for (final engine in CoreEngine.values) {
      group(engine.value, () {
        setUp(() => box.setCoreEngine(engine));

        test('connects, counts, pings and disconnects', () async {
          final stats = <VpnStats>[];
          box.watchStats().listen(stats.add);
          await box.connect(link);
          await until(() => statuses.last == VpnStatus.started);
          final port = await localPort();
          expect(await fetchThrough(port), TestSite.body);

          await until(() => stats.any((s) => s.downlinkTotal > 0));
          // Enough to matter: Xray's VLESS outbound does not count what goes
          // out together with the request header.
          await upload(port, 300 << 10);
          await until(() => stats.last.uplinkTotal > 200 << 10);
          final total = await box.getTotalTraffic();
          expect(total.upload, stats.last.uplinkTotal);
          expect(total.download, stats.last.downlinkTotal);

          expect(await box.pingConnected(), greaterThanOrEqualTo(0));
          expect(await box.ping(link), greaterThanOrEqualTo(0));
          await expectLater(
            corePid('aux'),
            throwsA(isA<FileSystemException>()),
          );

          final core = await corePid();
          await box.disconnect();
          expect(await box.getStatus(), VpnStatus.stopped);
          expect(Process.killPid(core, ProcessSignal.sigcont), isFalse);
          final count = stats.length;
          await Future<void>.delayed(const Duration(milliseconds: 1500));
          expect(stats.length, count, reason: 'no samples after the end');
          expect(statuses, [
            VpnStatus.stopped,
            VpnStatus.starting,
            VpnStatus.started,
            VpnStatus.stopping,
            VpnStatus.stopped,
          ]);
          expect(alerts, isEmpty);

          final again = await open(options_: null);
          expect(await again.getTotalTraffic(), isA<TotalTraffic>());
          expect(
            (await again.getTotalTraffic()).download,
            greaterThanOrEqualTo(total.download),
          );
        });

        test('replaces a connection without a gap', () async {
          await box.connect(link);
          await until(() => statuses.last == VpnStatus.started);
          final first = await corePid();
          await box.restart();
          await until(
            () => statuses.last == VpnStatus.started && statuses.length > 3,
          );
          expect(statuses.skip(1), [
            VpnStatus.starting,
            VpnStatus.started,
            VpnStatus.starting,
            VpnStatus.started,
          ]);
          expect(await corePid(), isNot(first));
          expect(await fetchThrough(await localPort()), TestSite.body);
        });

        test('a change of mind while starting', () async {
          await box.connect(link);
          await box.disconnect();
          expect(await box.getStatus(), VpnStatus.stopped);
          await box.connect(link);
          await box.connect(link);
          await until(() => statuses.last == VpnStatus.started);
          expect(await fetchThrough(await localPort()), TestSite.body);
          expect(alerts, isEmpty);
        });

        test('reports a crash', () async {
          await box.connect(link);
          await until(() => statuses.last == VpnStatus.started);
          Process.killPid(await corePid(), ProcessSignal.sigkill);
          await until(() => statuses.last == VpnStatus.stopped);
          await until(() => alerts.isNotEmpty);
          expect(alerts.single.type, VpnAlertType.coreCrashed);
          await box.restart();
          await until(() => statuses.last == VpnStatus.started);
        });

        test('reports a bad configuration', () async {
          final bad = engine == CoreEngine.xray
              ? '{"inbounds": [], "outbounds": [{"protocol": "nonsense"}]}'
              : '{"inbounds": [], "outbounds": [{"type": "nonsense"}]}';
          expect(
            await box.checkConfigJson(bad, engine: engine),
            contains('nonsense'),
          );
          await box.connectWithJson(bad, engine: engine);
          await until(() => alerts.isNotEmpty);
          expect(alerts.single.type, VpnAlertType.invalidConfig);
          expect(alerts.single.message, contains('nonsense'));
          expect(statuses.last, VpnStatus.stopped);
        });

        test('accepts a good configuration', () async {
          final good = box.buildConfig([ProxyProfile.parse(link)]);
          expect(await box.checkConfigJson(good, engine: engine), '');
        });

        test('reports a port that is taken', () async {
          final taken = await ServerSocket.bind('127.0.0.1', 0);
          await box.setConfigOptions(config.copyWith(socksPort: taken.port));
          await box.connect(link);
          await until(() => alerts.isNotEmpty);
          expect(alerts.single.type, VpnAlertType.startFailed);
          expect(alerts.single.message, contains('${taken.port}'));
          await taken.close();
        });

        test('logs', () async {
          await box.setConfigOptions(config.copyWith(logLevel: LogLevel.debug));
          final entries = <LogEntry>[];
          box.watchLogs().listen(entries.add);
          await box.connect(link);
          await until(() => statuses.last == VpnStatus.started);
          await until(() => entries.isNotEmpty);
          final logs = await box.getLogs();
          expect(logs, isNotEmpty);
          expect(logs.join(), isNot(contains('\x1b[')));
          await box.disconnect();
          await box.clearLogs();
          expect(await box.getLogs(), isEmpty);
          await until(() => entries.last.cleared);
        });
      });
    }

    test('the auxiliary core has one slot and cleans up', () async {
      final platform = V2rayBoxDesktop();
      await platform.setup(
        PlatformSetup(
          desktop: DesktopOptions(
            coreDirectory: desktop.coreDirectory,
            dataDirectory: '${temp.path}/other',
          ),
        ),
      );
      final port = await freePort();
      final aux = jsonEncode({
        'inbounds': [
          {'type': 'mixed', 'listen': '127.0.0.1', 'listen_port': port},
        ],
      });
      final starting = platform.startAuxCore(CoreEngine.singbox, aux);
      await expectLater(
        platform.startAuxCore(CoreEngine.singbox, aux),
        throwsA(isA<V2rayBoxException>().having((e) => e.code, 'code', 'busy')),
      );
      final handle = await starting;
      (await Socket.connect('127.0.0.1', port)).destroy();
      await platform.stopAuxCore(handle);
      await expectLater(
        Socket.connect('127.0.0.1', port),
        throwsA(isA<SocketException>()),
      );
      await expectLater(
        platform.startAuxCore(CoreEngine.xray, '{"inbounds": 5}'),
        throwsA(
          isA<V2rayBoxException>().having(
            (e) => e.code,
            'code',
            V2rayBoxErrorCode.invalidConfig,
          ),
        ),
      );
      final next = await platform.startAuxCore(CoreEngine.singbox, aux);
      expect(next, greaterThan(handle));
      await platform.stopAuxCore(handle);
      (await Socket.connect('127.0.0.1', port)).destroy();
      await platform.stopAuxCore(next);
    });

    test('a new Dart side finds no core left over', () async {
      await box.connect(link);
      await until(() => statuses.last == VpnStatus.started);
      final core = await corePid();
      // What a hot restart leaves: same process, same directory, new objects.
      final again = await open(options_: null);
      await until(() => !Process.killPid(core, ProcessSignal.sigcont));
      expect(await again.getStatus(), VpnStatus.stopped);
      await again.restart();
      await until(() async => await again.getStatus() == VpnStatus.started);
      await again.disconnect();
    });
  });
}
