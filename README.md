# v2ray_box

[![pub version](https://img.shields.io/pub/v/v2ray_box.svg)](https://pub.dev/packages/v2ray_box)
[![license: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![platforms](https://img.shields.io/badge/platforms-Android%20%7C%20iOS%20%7C%20macOS%20%7C%20Windows%20%7C%20Linux-lightgrey.svg)](#platforms)

A Flutter plugin for VPN and proxy connections with two cores,
[Xray-core](https://github.com/XTLS/Xray-core) and
[sing-box](https://github.com/SagerNet/sing-box). It reads share links and
subscriptions, creates the core configuration, runs the core, and reports
status, traffic and logs.

**Full guide:** [English](doc/guide.md) | [فارسی](doc/guide.fa.md) |
[Русский](doc/guide.ru.md) | [中文](doc/guide.zh.md)

Upgrading from 1.x? Version 2.0 has breaking changes. See the
[migration section](doc/guide.md#migration) and the [changelog](CHANGELOG.md).

## Features

- VPN mode for the whole device, and proxy mode with local SOCKS and HTTP ports
- Two cores, selected per connection: Xray-core v26.12.22 and sing-box v1.14.11
- Share links for 15 protocols, sing-box and Xray JSON, and subscriptions with
  traffic limit and expiry date
- Several servers in one connection: the fastest one, manual choice, or load
  balancing; and chains of two or more servers
- Delay tests through the proxy, one by one or for a whole list
- Routing rules by domain, address, port and protocol, with presets for a
  region, advertising and the local network
- DNS through the proxy, fake DNS, TLS fragment, noise and mux
- Live speed, total traffic, typed alerts, and logs
- Android: per-app proxy, start after boot, Quick Settings tile, always-on VPN
- iOS: on-demand connection and kill switch
- macOS, Windows, Linux: the system proxy is set during a connection and restored
  afterwards

## Platforms

| Platform | How the cores run | Status |
|---|---|---|
| Android 7.0+ | Xray inside the app process, sing-box as a child process | Ran end to end on one emulator (API 37, arm64); VPN mode also on one phone (Android 16) |
| iOS 15.0+ | One packet tunnel extension per core | Compiles, and the cores ran on the simulator; the tunnel has not yet run on a device |
| macOS | Official core executables as child processes | Proxy mode ran end to end on one Mac (arm64); VPN mode has not yet run |
| Windows | As on macOS | Not yet run |
| Linux | As on macOS | Proxy and VPN mode ran end to end in a container (arm64); not yet in a desktop session |

Version 2.0 is a rewrite. The [platform status](doc/guide.md#platform-status)
in the guide says exactly what was run and what was not. Test your target
platforms before you release an app.

## Requirements

- Flutter 3.38.0 or later, Dart 3.10.4 or later
- Android: API 24 or later
- iOS: 15.0 or later, a physical device, and a paid Apple developer account
- macOS, Windows, Linux: administrator rights for VPN mode, but not for proxy mode

## Installation

```bash
flutter pub add v2ray_box
```

### The cores are not included

You add the cores to your app with a tool of this package, at fixed versions. Run
it in the root folder of your app for each platform:

```bash
dart run v2ray_box:setup android # or ios, macos, windows, linux
```

- **Android.** The tool builds the cores. Then add two entries to
  `build.gradle.kts`. The manifest needs no change.
  [Android setup](doc/guide.md#android-setup)
- **iOS.** The tool builds the cores and copies the extension sources. Then add
  one packet tunnel extension target per core in Xcode, and set up an App Group.
  [iOS setup](doc/guide.md#ios-setup)
- **macOS, Windows, Linux.** The tool downloads the official executables and
  changes the project so that the app contains them. On macOS, VPN mode and the
  system proxy do not work in the App Sandbox.
  [Desktop setup](doc/guide.md#desktop-setup)

An app may ship one core only.

## Quick start

```dart
import 'package:v2ray_box/v2ray_box.dart';

final box = V2rayBox();

/// Call this once, when the app starts.
Future<void> setUp() async {
  await box.initialize();
  box.watchStatus().listen((status) => print(status.name));
  box.watchStats().listen(
    (s) => print('${s.formattedUplink} up, ${s.formattedDownlink} down'),
  );
  box.watchAlerts().listen((a) => print('${a.type}: ${a.message}'));
}

Future<void> start(String link) async {
  if (!await box.requestVpnPermission()) return;
  try {
    final profile = ProxyProfile.parse(link); // vless://, vmess://, ss://, ...
    await box.connectProfile(profile);
  } on FormatException catch (e) {
    print('Not a valid link: ${e.message}');
  } on V2rayBoxException catch (e) {
    print('${e.code}: ${e.message}');
  }
}

Future<void> stop() => box.disconnect();
```

`connectProfile` returns when the start is accepted. The status stream says when
the connection is up, and the alert stream says why it failed.

## More features

**Choose the core and the mode**

```dart
await box.setCoreEngine(CoreEngine.singbox);
await box.setServiceMode(VpnMode.proxy); // local ports only
```

**Subscriptions**

```dart
final sub = await box.fetchSubscription('https://example.com/sub/token');
print('${sub.title}: ${sub.profiles.length} servers');
await box.connectProfiles(sub.profiles, group: OutboundGroupType.urlTest);
```

All servers of a group must work with the selected core. Check them with
`profile.supports(engine)`.

**Delay tests**

```dart
box.watchPingResults().listen((r) => print('${r.profile.name}: ${r.delay}'));
await box.pingProfiles(profiles); // -1 means no answer
```

**Options**

```dart
await box.setConfigOptions(
  box.configOptions.copyWith(
    routing: const RoutingOptions(directRegion: 'ir', blockAds: true),
    fragment: const FragmentOptions(enabled: true),
  ),
);
await box.geoAssets.update(); // Xray needs geo data for region and ad rules
```

**Per-app proxy (Android)**

```dart
await box.setPerAppProxyList(['com.example.bank'], PerAppProxyMode.exclude);
await box.setPerAppProxyMode(PerAppProxyMode.exclude);
```

**Your own core configuration**

```dart
await box.connectWithJson(configJson); // Xray or sing-box, detected
```

## Protocols

| Protocol | Xray | sing-box |
|---|---|---|
| VLESS, VMess, Trojan | Yes | Yes |
| Shadowsocks (AEAD, 2022) | Yes | Yes |
| Hysteria2 | Yes | Yes |
| WireGuard | Yes | Yes |
| SOCKS5, HTTP proxy | Yes | Yes |
| VLESS encryption, MASQUE | Yes | No |
| TUIC, Hysteria 1, AnyTLS, Snell, SSH, Naive | No | Yes |
| ShadowTLS, v2ray-plugin (with Shadowsocks) | No | Yes |

| Transport | Xray | sing-box |
|---|---|---|
| TCP, WebSocket, gRPC, HTTPUpgrade | Yes | Yes |
| XHTTP, mKCP | Yes | No |
| HTTP/2, QUIC | No | Yes |

TLS and REALITY work with both cores. The guide has the
[complete table](doc/guide.md#protocol-support) with the exceptions.

## Example app

The [example](example) is a complete client: servers, subscriptions, groups, delay
tests, routing, per-app proxy and logs, with Riverpod and a feature-first
structure. Its [README](example/README.md) lists which file shows which package
call.

| | | | |
|---|---|---|---|
| ![Connected with Xray in VPN mode](doc/images/android-connect.png) | ![Servers of a subscription with usage and delays](doc/images/android-servers.png) | ![Routing, per-app proxy and options against blocking](doc/images/android-settings.png) | ![Log, configuration, core versions and what the device supports](doc/images/android-tools.png) |

The pictures are from an Android phone. The same app runs in a
[wide window](doc/images/example-wide.png) on a desktop.

## Documentation

- [Guide](doc/guide.md), also in [فارسی](doc/guide.fa.md),
  [Русский](doc/guide.ru.md) and [中文](doc/guide.zh.md)
- [Troubleshooting](doc/guide.md#troubleshooting)
- [Migration from 1.x](doc/guide.md#migration)
- [Example app](example)
- [Changelog](CHANGELOG.md)

## Issues

Report problems in the
[issue tracker](https://github.com/pesaregorg/v2ray_box/issues). Include the
platform, the core, the mode and the log. Remove server addresses and
credentials first.

## License

[MIT](LICENSE). The cores have their own licences:
[Xray-core](https://github.com/XTLS/Xray-core/blob/main/LICENSE) (MPL-2.0),
[sing-box](https://github.com/SagerNet/sing-box/blob/HEAD/LICENSE)
(GPL-3.0-or-later) and
[libXray](https://github.com/XTLS/libXray/blob/main/LICENSE). When you distribute
an app with a core, you must comply with its licence; see
[the guide](doc/guide.md#core-licences).
