import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:v2ray_box/v2ray_box.dart';
import 'package:v2ray_box_example/app.dart';

import 'fake_platform.dart';
import 'helpers.dart';

const phone = Size(360, 740);
const desktop = Size(1280, 800);

void main() {
  setUp(useEmptyPreferences);

  Future<void> open(
    WidgetTester tester,
    V2rayBoxPlatform platform, {
    Size size = phone,
    Brightness brightness = Brightness.light,
  }) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = size;
    tester.platformDispatcher.platformBrightnessTestValue = brightness;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(
      ProviderScope(
        overrides: overridesFor(platform),
        retry: (_, _) => null,
        child: const V2rayBoxApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> add(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text('Add server').first);
    await tester.tap(find.text('Add server').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), text);
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Add').last);
    await tester.pumpAndSettle();
  }

  /// Connecting looks for free ports, which needs real time.
  Future<void> connect(WidgetTester tester) async {
    await tester.tap(find.widgetWithText(FilledButton, 'Connect'));
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  // An overflow or a missing colour fails these by itself.
  for (final brightness in Brightness.values) {
    for (final (name, size) in [('phone', phone), ('desktop', desktop)]) {
      testWidgets('every screen, ${brightness.name}, $name', (tester) async {
        final platform = FakePlatform();
        await open(tester, platform, size: size, brightness: brightness);
        expect(
          find.byType(NavigationBar),
          size == phone ? findsOneWidget : findsNothing,
        );
        expect(
          Theme.of(tester.element(find.text('Not connected'))).brightness,
          brightness,
        );

        await add(tester, '${vless('First server')}\n$tuic');
        expect(find.text('First server'), findsWidgets);

        await connect(tester);
        expect(find.text('Connected'), findsOneWidget);
        platform.stats.add(const VpnStats(downlink: 3 << 20, uplink: 900));
        await tester.pumpAndSettle();
        expect(find.text('3.0 MB/s'), findsOneWidget);

        for (final screen in ['Servers', 'Settings', 'Tools']) {
          await tester.tap(find.text(screen).last);
          await tester.pumpAndSettle();
        }
        expect(find.text('26.12.22'), findsOneWidget);
        await tester.tap(find.text('Next configuration'));
        await tester.pumpAndSettle();
        expect(find.textContaining('"outbounds"'), findsOneWidget);

        await tester.pumpWidget(const SizedBox());
      });
    }
  }

  testWidgets('large text does not break the first screen', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    await open(tester, FakePlatform());
    await add(tester, vless('A server with a rather long name for a phone'));
    expect(find.text('Connect'), findsWidgets);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a wrong link is explained in the sheet', (tester) async {
    await open(tester, FakePlatform());
    await add(tester, 'hello');
    expect(find.textContaining('not a share link'), findsOneWidget);
  });

  testWidgets('offers the other core when this one cannot run the server', (
    tester,
  ) async {
    final platform = FakePlatform();
    await open(tester, platform);
    await add(tester, tuic);
    await tester.tap(find.text('Use sing-box'));
    await tester.pumpAndSettle();
    expect(platform.settings['core_engine'], 'singbox');
    expect(find.text('Use sing-box'), findsNothing);
  });

  testWidgets('settings show only what applies', (tester) async {
    await open(tester, FakePlatform(), size: desktop);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('HTTP port'), findsOneWidget);
    expect(find.text('Apps'), findsOneWidget);
    expect(find.text('Connect after a restart'), findsOneWidget);
    expect(find.text('Piece size'), findsNothing);
    await tester.tap(find.text('Split the TLS handshake'));
    await tester.pumpAndSettle();
    expect(find.text('Piece size'), findsOneWidget);
  });

  testWidgets('desktop settings: system proxy in proxy mode, no app list', (
    tester,
  ) async {
    final platform = FakePlatform(
      capabilities: const {
        PlatformCapability.vpn,
        PlatformCapability.proxy,
        PlatformCapability.systemProxy,
      },
    )..settings['service_mode'] = 'proxy';
    await open(tester, platform, size: desktop);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Set the system proxy'), findsOneWidget);
    expect(find.text('Apps'), findsNothing);
    expect(find.text('Connect after a restart'), findsNothing);
    expect(find.text('MTU'), findsNothing);
  });

  testWidgets('settings show what is saved, also on a tab opened later', (
    tester,
  ) async {
    final platform = FakePlatform()
      ..settings['service_mode'] = 'proxy'
      ..settings['config_options'] = jsonEncode(
        const ConfigOptions(socksPort: 0, httpPort: 0).toJson(),
      );
    await open(tester, platform, size: desktop);
    expect(find.textContaining('a free port (SOCKS5)'), findsOneWidget);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Any free port'), findsNWidgets(2));
    expect(
      find.text('Open in VPN mode too, for apps that want it.'),
      findsNothing,
    );
  });

  testWidgets('tells a desktop user what VPN mode costs', (tester) async {
    final platform = FakePlatform(
      capabilities: const {
        PlatformCapability.vpn,
        PlatformCapability.proxy,
        PlatformCapability.systemProxy,
      },
    )..settings['service_mode'] = 'proxy';
    await open(tester, platform, size: desktop);
    expect(find.textContaining('follow the system proxy'), findsOneWidget);
    await tester.tap(find.text('VPN'));
    await tester.pumpAndSettle();
    expect(find.textContaining('administrator password'), findsOneWidget);
    expect(platform.settings['service_mode'], 'vpn');
  });

  testWidgets('stays usable where the platform is not supported', (
    tester,
  ) async {
    await open(tester, FakePlatform(unsupported: true), size: desktop);
    expect(find.textContaining('Not supported here'), findsOneWidget);
    await add(tester, vless('Home'));
    await connect(tester);
    expect(find.text('Not connected'), findsOneWidget);
    expect(find.byType(SnackBar), findsOneWidget);
    for (final screen in ['Servers', 'Settings', 'Tools']) {
      await tester.tap(find.text(screen).last);
      await tester.pumpAndSettle();
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('shows problems the platform reports', (tester) async {
    final platform = FakePlatform();
    await open(tester, platform);
    platform.alerts.add(
      const VpnAlert(type: VpnAlertType.coreCrashed, message: 'exit code 2'),
    );
    await tester.pumpAndSettle();
    expect(find.text('The core stopped: exit code 2'), findsOneWidget);
  });

  testWidgets('a sheet survives the keyboard inset iOS reports below zero', (
    tester,
  ) async {
    await open(tester, FakePlatform());
    await tester.tap(find.text('Add server').first);
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: -30);
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('chooses apps for the tunnel', (tester) async {
    final platform = FakePlatform();
    await open(tester, platform, size: desktop);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apps'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Only chosen'));
    await tester.pumpAndSettle();
    expect(find.text('System thing'), findsNothing);
    await tester.tap(find.text('Atlas'));
    await tester.pumpAndSettle();
    expect(platform.settings['per_app_include_list'], '["org.a"]');
  });
}
