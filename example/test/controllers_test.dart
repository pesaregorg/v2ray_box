import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:v2ray_box/v2ray_box.dart';
import 'package:v2ray_box_example/features/connection/presentation/connection_controller.dart';
import 'package:v2ray_box_example/features/profiles/domain/saved_profile.dart';
import 'package:v2ray_box_example/features/profiles/presentation/profiles_controller.dart';
import 'package:v2ray_box_example/features/settings/presentation/settings_controller.dart';
import 'package:v2ray_box_example/features/tools/presentation/logs_controller.dart';

import 'fake_platform.dart';
import 'helpers.dart';

/// Lets streams and saved settings arrive.
Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 20));

void main() {
  setUp(useEmptyPreferences);

  late FakePlatform platform;
  late ProviderContainer c;

  Future<void> open([FakePlatform? p]) async {
    platform = p ?? FakePlatform();
    c = containerFor(platform);
    c.listen(connectionControllerProvider, (_, _) {});
    await c.read(settingsControllerProvider.future);
    await c.read(perAppControllerProvider.future).then((_) {}, onError: (_) {});
    await settle();
  }

  ProfilesController profiles() => c.read(profilesControllerProvider.notifier);
  ConnectionController connection() =>
      c.read(connectionControllerProvider.notifier);

  test('adds a link, connects, follows the status and disconnects', () async {
    await open();
    expect(await profiles().import(vless('Home')), '1 server added');
    await connection().connect();
    await settle();

    expect(platform.started.single.name, 'Home');
    expect(platform.started.single.engine, CoreEngine.xray);
    final state = c.read(connectionControllerProvider);
    expect(state.isConnected, true);
    expect(state.since, isNotNull);

    await connection().disconnect();
    await settle();
    expect(c.read(connectionControllerProvider).status, VpnStatus.stopped);
  });

  test('connects to a core configuration with its own core', () async {
    await open();
    await profiles().import(
      '{"outbounds":[{"type":"direct","tag":"proxy"}],"remarks":"Raw"}',
    );
    await connection().connect();
    expect(platform.started.single.engine, CoreEngine.singbox);
    expect(platform.started.single.name, 'Raw');
  });

  test('connects through a chain', () async {
    await open();
    await profiles().import(vless('Entry', host: '198.51.100.7'));
    await profiles().import(vless('Exit', host: '198.51.100.8'));
    final library = await c.read(profilesControllerProvider.future);
    final [exit as ServerEntry, entry] = library.profiles;
    await profiles().change(
      (l) => l.replace(exit.withDetour(entry.id)).select([exit.id]),
    );
    await connection().connect();
    expect(
      platform.started.single.config,
      allOf(contains('198.51.100.7'), contains('198.51.100.8')),
    );
  });

  test('a refused permission leaves the app disconnected', () async {
    await open(FakePlatform()..permission = false);
    await profiles().import(vless('Home'));
    await expectLater(
      connection().connect(),
      throwsA(
        isA<V2rayBoxException>().having(
          (e) => e.code,
          'code',
          V2rayBoxErrorCode.permissionDenied,
        ),
      ),
    );
    expect(c.read(connectionControllerProvider).status, VpnStatus.stopped);
    expect(platform.started, isEmpty);
  });

  test('a missing core leaves the app disconnected', () async {
    await open(
      FakePlatform()
        ..startFailure = const V2rayBoxException(V2rayBoxErrorCode.coreMissing),
    );
    await profiles().import(vless('Home'));
    await expectLater(
      connection().connect(),
      throwsA(isA<V2rayBoxException>()),
    );
    expect(c.read(connectionControllerProvider).status, VpnStatus.stopped);
  });

  test('choosing another server moves a running connection', () async {
    await open();
    await profiles().import('${vless('A', port: 1)}\n${vless('B', port: 2)}');
    final library = await c.read(profilesControllerProvider.future);
    await connection().select([library.profiles.last.id]);
    expect(platform.started, isEmpty);
    await connection().connect();
    await settle();
    await connection().select([library.profiles.first.id]);
    expect(platform.started.map((r) => r.name), ['B', 'A']);
  });

  test('a changed setting asks for a reconnect', () async {
    await open();
    await profiles().import(vless('Home'));
    await connection().connect();
    await settle();
    expect(c.read(connectionControllerProvider).needsReconnect, false);

    final settings = c.read(settingsControllerProvider.notifier);
    // Not part of the connection.
    await settings.changeApp((a) => a.copyWith(startOnBoot: true));
    expect(c.read(connectionControllerProvider).needsReconnect, false);
    expect(platform.setups.last.android.startOnBoot, true);
    await settings.changeApp((a) => a.copyWith(killSwitch: true));
    expect(platform.setups.last.ios.killSwitch, true);
    expect(c.read(connectionControllerProvider).needsReconnect, true);
    await connection().connect();
    await settle();

    await settings.changeOptions((o) => o.copyWith(ipv6Mode: Ipv6Mode.only));
    expect(c.read(connectionControllerProvider).needsReconnect, true);
    await connection().connect();
    await settle();
    expect(c.read(connectionControllerProvider).needsReconnect, false);
  });

  test(
    'a connection made before the app opened keeps its start time',
    () async {
      await open();
      expect(await profiles().import(vless('Home')), '1 server added');
      await connection().connect();
      await settle();
      final first = c.read(connectionControllerProvider);
      expect(first.since, isNotNull);

      // The app again, on the same device, while the connection is still up.
      await open(platform);
      final again = c.read(connectionControllerProvider);
      expect(again.isConnected, true);
      expect(again.since, first.since);
      expect(again.active!.profiles.single.name, 'Home');
    },
  );

  test('a connection the package knows nothing of has no start time', () async {
    await open(FakePlatform()..emit(VpnStatus.started));
    final state = c.read(connectionControllerProvider);
    expect(state.isConnected, true);
    expect(state.since, null);
  });

  test('keeps a minute of speed and starts over', () async {
    await open();
    await profiles().import(vless('Home'));
    c.listen(speedControllerProvider, (_, _) {});
    await connection().connect();
    await settle();
    for (var i = 0; i < 70; i++) {
      platform.stats.add(VpnStats(downlink: i));
    }
    await settle();
    expect(c.read(speedControllerProvider).samples.length, 60);
    expect(c.read(speedControllerProvider).latest.downlink, 69);
    await connection().disconnect();
    await settle();
    expect(c.read(speedControllerProvider).samples, isEmpty);
  });

  test('settings survive a restart of the app', () async {
    await open();
    final settings = c.read(settingsControllerProvider.notifier);
    await settings.change(
      (s) => s.copyWith(engine: CoreEngine.singbox, mode: VpnMode.proxy),
    );
    await settings.changeOptions((o) => o.copyWith(socksPort: 3000));
    await settings.changeApp((a) => a.copyWith(quickSettingsTile: true));

    await open(FakePlatform()..settings.addAll(platform.settings));
    final loaded = await c.read(settingsControllerProvider.future);
    expect(loaded.engine, CoreEngine.singbox);
    expect(loaded.mode, VpnMode.proxy);
    expect(loaded.options.socksPort, 3000);
    expect(platform.setups.first.android.quickSettingsTile, true);
  });

  test('a platform without support only fails to connect', () async {
    await open(FakePlatform(unsupported: true));
    expect(
      (await c.read(startupProvider.future))?.code,
      V2rayBoxErrorCode.unsupported,
    );
    expect((await c.read(coreInfoProvider.future)).capabilities, isEmpty);
    expect(await profiles().import(vless('Home')), '1 server added');
    await expectLater(
      connection().connect(),
      throwsA(isA<V2rayBoxException>()),
    );
    expect(c.read(connectionControllerProvider).status, VpnStatus.stopped);
  });

  test('downloads a subscription and keeps the list when it breaks', () async {
    await open();
    var body = '${vless('One')}\n$tuic';
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) {
      request.response.headers
        ..set('profile-title', 'My plan')
        ..set('subscription-userinfo', 'upload=1; download=2; total=30');
      request.response.write(body);
      unawaited(request.response.close());
    });

    final url = 'http://127.0.0.1:${server.port}/sub';
    expect(await profiles().import(url), 'Subscription added with 2 servers');
    var library = await c.read(profilesControllerProvider.future);
    final subscription = library.subscriptions.single;
    expect(subscription.title, 'My plan');
    expect(subscription.used, 3);
    expect(library.section(subscription.id).length, 2);

    body = '<html>gone</html>';
    await expectLater(
      profiles().refreshSubscription(subscription.id),
      throwsFormatException,
    );
    library = await c.read(profilesControllerProvider.future);
    expect(library.section(subscription.id).length, 2);
  });

  test('tests delays, stores them, and runs one test at a time', () async {
    await open();
    final open1 = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(open1.close);
    final closed = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final closedPort = closed.port;
    await closed.close();
    await profiles().import(
      '${vless('Up', host: '127.0.0.1', port: open1.port)}\n'
      '${vless('Down', host: '127.0.0.1', port: closedPort)}',
    );
    var library = await c.read(profilesControllerProvider.future);
    final tests = c.read(delayTestControllerProvider.notifier);
    final running = tests.run(library.profiles, PingMode.tcp);
    await Future<void>.delayed(Duration.zero);
    expect(c.read(delayTestControllerProvider).total, 2);
    await expectLater(
      tests.run(library.profiles, PingMode.tcp),
      throwsA(isA<V2rayBoxException>()),
    );
    await running;
    library = await c.read(profilesControllerProvider.future);
    expect(library.profiles.first.delay, greaterThanOrEqualTo(0));
    expect(library.profiles.last.delay, failedDelay);
    expect(c.read(delayTestControllerProvider).isRunning, false);
  });

  test('the log starts with the old lines, follows and clears', () async {
    await open(FakePlatform()..logs = ['2026 [Warning] old']);
    c.listen(logsControllerProvider, (_, _) {});
    await c.read(logsControllerProvider.future);
    platform.logEntries.add(const LogEntry('2026 [Error] new'));
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(c.read(logsControllerProvider).value!.map((l) => l.level), [
      LogLevel.warning,
      LogLevel.error,
    ]);
    await c.read(logsControllerProvider.notifier).clear();
    await settle();
    expect(c.read(logsControllerProvider).value, isEmpty);
  });
}
