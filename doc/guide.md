English | [فارسی](guide.fa.md) | [Русский](guide.ru.md) | [中文](guide.zh.md)

# v2ray_box guide

This guide covers `v2ray_box` 2.0. For a short overview, see the
[README](../README.md). For the list of changes, see the
[changelog](../CHANGELOG.md).

The example app on an Android phone:

| | | | |
|---|---|---|---|
| ![Connected with Xray in VPN mode](images/android-connect.png) | ![Servers of a subscription with usage and delays](images/android-servers.png) | ![Routing, per-app proxy and options against blocking](images/android-settings.png) | ![Log, configuration, core versions and what the device supports](images/android-tools.png) |

## Contents

1. [Concepts](#concepts)
2. [Platform status](#platform-status)
3. [Installation](#installation)
4. [Android setup](#android-setup)
5. [iOS setup](#ios-setup)
6. [Desktop setup: macOS, Windows, Linux](#desktop-setup)
7. [Initialisation](#initialisation)
8. [Profiles](#profiles)
9. [Protocol and transport support](#protocol-support)
10. [Connecting](#connecting)
11. [Status, traffic, alerts and logs](#observation)
12. [Errors](#errors)
13. [Delay tests](#delay-tests)
14. [Subscriptions](#subscriptions)
15. [Configuration options](#configuration-options)
16. [Per-app proxy](#per-app-proxy)
17. [Geo data](#geo-data)
18. [Server groups](#server-groups)
19. [Platform behaviour](#platform-behaviour)
20. [Security](#security)
21. [Troubleshooting](#troubleshooting)
22. [Migration from 1.x](#migration)

<a id="concepts"></a>
## 1. Concepts

### Two cores

The package runs a connection with one of two programs, called cores:

- [Xray-core](https://github.com/XTLS/Xray-core), version v26.12.22
- [sing-box](https://github.com/SagerNet/sing-box), version v1.14.11

An app can ship one core or both. The core is chosen per connection.

| Choose | When |
|---|---|
| Xray | Servers use XHTTP, mKCP, VLESS encryption or MASQUE; you need certificate pinning; you want to spread connections over several servers |
| sing-box | Servers use TUIC, Hysteria 1, AnyTLS, Snell, SSH, Naive or ShadowTLS; links ask to skip certificate verification; users choose a server manually inside a running group |

Most other servers run on both cores. `ProxyProfile.supports` answers the
question for one server; see [section 9](#protocol-support).

### Two modes

- **VPN mode** (`VpnMode.vpn`, the default) sends the traffic of the whole
  device through a tunnel.
- **Proxy mode** (`VpnMode.proxy`) only opens local SOCKS and HTTP ports. Apps
  use them through their own proxy settings. On desktop, the package can also
  set the proxy of the operating system.

The local ports are open in both modes.

### How the package is built

Share links, subscriptions and core configurations are handled in Dart, once
for all platforms. The platform code only runs a core, owns the tunnel, and
reports status, traffic and logs.

| Platform | Xray | sing-box | Tunnel |
|---|---|---|---|
| Android | Library inside the app process | Child process | `VpnService` |
| iOS | Packet tunnel extension | A second packet tunnel extension | Network Extension |
| macOS, Windows, Linux | Official executable as a child process | Official executable as a child process | Created by the core, which then needs administrator rights |

On Android, a child process cannot receive the tunnel device. In VPN mode with
sing-box, a small Xray instance therefore reads the tunnel and passes the
traffic to sing-box on a local port. This is why sing-box in VPN mode also
needs the Xray library on Android.

<a id="platform-status"></a>
## 2. Platform status

Version 2.0 is a rewrite, and not every part has run on real hardware. Test the
combinations that your app uses before you release it.

Meaning of the status column:

- **Emulator**: ran end to end on an Android emulator, with traffic that
  arrived at a server.
- **Mac**: the same, on one Mac.
- **Container**: the same, in a Linux container.
- **Parts**: some parts ran, but never the whole path.
- **Not run**: the code is written, but this combination has never run.

| Platform | Mode | Core | Status | Detail |
|---|---|---|---|---|
| Android | VPN | Xray | Emulator | One emulator: API 37, arm64, 18 end-to-end checks. One phone: Android 16, arm64, connected by hand with a debug and a release build of the example app. Not run: an older Android version, x86_64, IPv6 inside the tunnel |
| Android | VPN | sing-box | Emulator | As above |
| Android | Proxy | both | Emulator | The emulator checks only; not run on a phone |
| iOS | VPN | Xray | Not run | The core code ran on the simulator, outside the extension. The example app builds with both extensions, but no extension has ever run |
| iOS | VPN | sing-box | Not run | As above |
| iOS | Proxy | both | Not run | Proxy mode uses the same extension. Only the core code ran, on the simulator |
| iOS | Delay test and validation in the app | sing-box | Parts | Ran on the simulator, not on a device |
| macOS | Proxy | both | Mac | arm64. Also ran as a release build with the bundled official executables. The system proxy was set and restored. Not run: an Intel Mac, a Developer ID signature, notarization |
| macOS | VPN | both | Not run | The tunnel needs an administrator password, and no test has given one |
| Windows | Proxy, VPN | both | Not run | Only unit tests, with a simulated system |
| Linux | Proxy | both | Container | arm64. The proxy settings of GNOME and KDE 6 were set and restored. Not run: x86_64, a real desktop session |
| Linux | VPN | both | Container | arm64. Ran as root, with file capabilities, and with `sudo`. Not run: x86_64, the prompt of `pkexec`, a real systemd-resolved, a real desktop session |

IPv6 inside the tunnel has not been tested on any platform.

The generated configurations were checked separately. For every protocol in
[section 9](#protocol-support), except where the table says otherwise, a client
configuration was started with the real core on macOS in proxy mode and carried
traffic through a local test server, which ran the real Xray or sing-box (or the
SSH server of macOS).

<a id="installation"></a>
## 3. Installation

Requirements: Flutter 3.38.0 or later and Dart 3.10.4 or later.

```bash
flutter pub add v2ray_box
```

The cores are not part of the package. You add them with a tool of the package.
Run it in the root folder of your app, once for each platform of your app:

```bash
dart run v2ray_box:setup android # or ios, macos, windows, linux
```

| Platform | What the tool does |
|---|---|
| `android`, `ios` | Builds the cores from source code |
| `macos`, `windows`, `linux` | Downloads the official releases of the cores and changes the project so that the app contains them |

On every platform, `--core xray` or `--core sing-box` selects one core. Without
it, you get both. `dart run v2ray_box:setup --help` prints all options.

Run the tool again after every upgrade of the package. The core files are large
and do not belong in Git, so run the tool on every computer that builds the app,
also on a build server.

For Android and iOS, the tool runs Bash scripts. They were run on macOS only.
Options after `--` are passed on to these scripts. Without `--core`, both scripts
get them. An option that only one script knows therefore needs `--core`:

```bash
dart run v2ray_box:setup android -- --android-abis arm64-v8a
dart run v2ray_box:setup android --core xray -- --libxray-ref v26.12.22
```

<a id="android-setup"></a>
## 4. Android setup

Minimum Android version: 7.0 (API 24).

1. **Build the cores.** You need Git, Go, Python 3, `unzip`, a JDK, and the
   Android SDK with an NDK. Go downloads the exact toolchain version by itself.

   ```bash
   dart run v2ray_box:setup android
   ```

   | Core | Output |
   |---|---|
   | Xray | `android/app/libs/libxray.aar` |
   | sing-box | `android/app/src/main/jniLibs/<abi>/libsingbox.so` |

   Options of the build scripts, after `--`:

   | Option | Core | Meaning | Default |
   |---|---|---|---|
   | `--android-abis <csv>` | both | Processor types to build | `arm64-v8a,x86_64` |
   | `--android-api <level>` | both | Minimum API level | `24` |
   | `--libxray-ref <ref>` | Xray | libXray tag, branch or commit | `v26.12.22` |
   | `--singbox-ref <ref>` | sing-box | sing-box tag, branch or commit | `v1.14.11` |
   | `--tags <csv>` | sing-box | sing-box build tags | the Android release tags of sing-box |

   An app may ship one core only. With Xray alone, both modes work. With
   sing-box alone, only proxy mode works, because sing-box in VPN mode needs
   `libxray.aar` as well.

2. **Change `android/app/build.gradle.kts`.**

   ```kotlin
   android {
       defaultConfig {
           minSdk = 24 // or higher
       }
       // sing-box is an executable: Android must extract it to run it.
       packaging {
           jniLibs {
               useLegacyPackaging = true
           }
       }
   }

   // Xray-core
   dependencies {
       implementation(fileTree("libs") { include("*.aar") })
   }
   ```

3. **Do not change the manifest.** The package declares its services and
   permissions itself. Do not copy them into your app, and do not add
   `usesCleartextTraffic`.

4. **Build only for the processor types that have cores.**

   ```bash
   flutter build appbundle --target-platform android-arm64,android-x64
   ```

Keep the built core files out of Git. They are large and can be rebuilt.

### Core sizes on Android

Built for arm64 with the default options, `libsingbox.so` has about 71 MB and
the Xray library about 32 MB. Compressed, they have about 24 MB and 13 MB. If
your app does not need sing-box, leave it out.

### Google Play

- **VPN declaration.** Google Play asks every app that uses `VpnService` to
  complete a declaration form in Play Console and to describe the use of
  `VpnService` in the store listing. The traffic between the device and the VPN
  server must be encrypted. See
  [Google's requirements](https://support.google.com/googleplay/android-developer/answer/12564964).
- **Foreground service declaration.** Google Play asks for a declaration of the
  foreground service types an app uses. The package uses `systemExempted` in VPN mode
  and `specialUse` in proxy mode. See
  [Google's description](https://support.google.com/googleplay/android-developer/answer/13392821).
  An app that never uses proxy mode can remove the second permission from its
  manifest:

  ```xml
  <manifest xmlns:android="http://schemas.android.com/apk/res/android"
      xmlns:tools="http://schemas.android.com/tools">
      <uses-permission
          android:name="android.permission.FOREGROUND_SERVICE_SPECIAL_USE"
          tools:node="remove" />
  </manifest>
  ```

- **`QUERY_ALL_PACKAGES`.** The package does not declare this permission.
  `getInstalledApps` lists every app that has a launcher icon without it. If your
  app needs all packages, declare the permission in your own manifest and
  justify it in Play Console.

<a id="ios-setup"></a>
## 5. iOS setup

Minimum iOS version: 15.0. The plugin supports CocoaPods and Swift Package
Manager.

On iOS, a VPN runs in a separate program, the packet tunnel extension. The two
cores cannot be linked into the same extension: the combination crashes when it
runs. **An app with both cores therefore needs two extension targets.** An app
with one core needs one.

A tunnel does not run in the iOS Simulator. You need a physical device and a
paid Apple developer account. A free Apple ID cannot sign the Network Extension
capability.

1. **Build the cores.** You need Xcode, and Go 1.21 or later.

   ```bash
   dart run v2ray_box:setup ios
   ```

   For one core, add `--core xray` or `--core sing-box`. The output is
   `ios/Frameworks/LibXray.xcframework` (about 116 MB on disk) and
   `ios/Frameworks/Libbox.xcframework` (about 382 MB on disk). Keep both out of
   Git. The script options `--libxray-ref` (Xray) and `--singbox-ref` (sing-box)
   select another version. The environment variable `CORE_GOPROXY` selects
   another Go module proxy.

2. **Check the extension sources.** The same command copied them into
   `ios/XrayTunnel/` and `ios/SingboxTunnel/`. The app and the extension must
   match, so copy the sources again after every upgrade of the package. The tool
   does this every time it runs. To copy without building the cores:

   ```bash
   dart run v2ray_box:setup ios --sources-only
   ```

   Use the same `--core` option as in step 1. An existing `Info.plist` or
   entitlements file is not overwritten.

3. **Create the extension targets in Xcode.** Do this once per core. Select
   File > New > Target > Network Extension, then the provider type Packet Tunnel
   and the language Swift. Name the target `XrayTunnel` or `SingboxTunnel`.
   Delete the generated Swift file and add the files of the copied folder to the
   target. Never add `XrayTunnel.swift` and `SingboxTunnel.swift` to the same
   target.

   Set these build settings on the target (the example is for Xray):

   | Setting | Value |
   |---|---|
   | iOS Deployment Target | `15.0` |
   | `INFOPLIST_FILE` | `XrayTunnel/Info.plist` |
   | `GENERATE_INFOPLIST_FILE` | `NO` |
   | `CODE_SIGN_ENTITLEMENTS` | `XrayTunnel/PacketTunnel.entitlements` |
   | `V2RAY_BOX_ENGINE` | `xray` or `singbox` |
   | `DEAD_CODE_STRIPPING` | `YES` (Libbox does not link without it) |

   Make sure that `Info.plist` is not listed in the build phase Copy Bundle
   Resources.

   Create the file `ios/Flutter/Tunnel.xcconfig` with this single line, and select it as
   the base configuration of the extension target:

   ```text
   #include "Generated.xcconfig"
   ```

   It gives the extension the version number of the app. Do not use
   `Debug.xcconfig` or `Release.xcconfig` here: with CocoaPods, they link the
   pods of the app into the extension.

4. **Link the framework.** Add the framework to its extension target with the
   option **Do Not Embed**. Then set Other Linker Flags of the target:

   | Target | Framework | Other Linker Flags |
   |---|---|---|
   | `XrayTunnel` | `LibXray.xcframework` | `-lresolv` |
   | `SingboxTunnel` | `Libbox.xcframework` | `-lresolv -lc++ -framework CoreText -framework UIKit` |

5. **Set up the App Group.** The app and its extensions share data through an App
   Group.
   - Add a build setting `V2RAY_BOX_APP_GROUP` at the project level, with a
     value such as `group.com.example.app`.
   - For Runner and for every extension, add the capabilities App Groups (with
     this group) and Network Extensions (with Packet Tunnel).
   - The entitlements of Runner need the same two keys as the copied
     `PacketTunnel.entitlements`.

6. **Tell the app the group name.** Add this to `ios/Runner/Info.plist`:

   ```xml
   <key>V2rayBoxAppGroup</key>
   <string>$(V2RAY_BOX_APP_GROUP)</string>
   ```

   You can pass `IosOptions(appGroup: ...)` to `initialize` instead. The package finds the
   extensions by itself. `IosOptions` can also name their bundle identifiers.

7. **Check the build phases of Runner.** "Embed Foundation Extensions" must be
   above "Thin Binary". Otherwise Xcode reports a dependency cycle.

<a id="ios-aux-core"></a>
### Optional: delay tests and validation inside the app

Without this step, `ping` on iOS only measures the time to open a TCP
connection, and `checkConfigJson` throws an error with the code `unsupported`.
The step adds about 80 MB to the app.

1. Run `dart run v2ray_box:setup ios --sources-only --aux`, with the same
   `--core` option as before. It creates `ios/Runner/V2rayBoxAux/`. Add the files
   of this folder to the Runner target. This step needs `Libbox.xcframework`, also
   in an app that uses Xray only.
2. Link `Libbox.xcframework` to Runner with **Do Not Embed**, and give Runner
   the linker flags of the `SingboxTunnel` target.
3. Register the core in `AppDelegate`, before the plugins are registered:

   ```swift
   import Flutter
   import UIKit
   import v2ray_box

   @main
   @objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
     override func application(
       _ application: UIApplication,
       didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
     ) -> Bool {
       V2rayBoxPlugin.auxCore = LibboxAuxCore()
       return super.application(application, didFinishLaunchingWithOptions: launchOptions)
     }

     func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
       GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
     }
   }
   ```

Only sing-box can run inside the app. Servers that need Xray still get a TCP
test on iOS.

### App Store

Section 5.4 of the
[App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/)
has rules for VPN apps. Among them: the developer account must belong to an
organisation, the app must say on a screen which user data it collects before
the user can use the service, and a licence must be named in the review notes for
territories that require one.

<a id="desktop-setup"></a>
## 6. Desktop setup: macOS, Windows, Linux

The three desktop platforms share one implementation in Dart. It runs the
official `xray` and `sing-box` executables as child processes. No plugin code in
C++ or Swift is involved. What has run so far is in
[section 2](#platform-status).

<a id="desktop-cores"></a>
### Adding the cores

Run the tool for each desktop platform of your app, before `flutter build` or
`flutter run`:

```bash
dart run v2ray_box:setup macos # or windows, linux
```

| Option | Meaning | Default |
|---|---|---|
| `--core xray` or `--core sing-box` | Add one core only | both |
| `--arch x64`, `--arch arm64` or `--arch universal` | Processor type. `universal` exists for macOS only | macOS: `universal`; Windows and Linux: the type of this computer |
| `--force` | Download again | off |

The tool does two things:

1. It downloads the official releases, checks their SHA-256 values, and puts the
   files into `<platform>/cores`. Git ignores this folder.
2. It changes the project of the app once, so that every build copies the cores
   into the app. Commit this change.

| Platform | Changed file | Where the cores are in the built app |
|---|---|---|
| macOS | `macos/Runner.xcodeproj/project.pbxproj` | `Contents/Helpers` |
| Windows | `windows/CMakeLists.txt` | the folder `cores` next to the executable |
| Linux | `linux/CMakeLists.txt` | the folder `cores` next to the executable |

If `<platform>/cores` is missing, the app still builds, with a warning. A
connection then fails with `core_missing`.

### Options

`DesktopOptions` has three fields:

| Field | Meaning | Default |
|---|---|---|
| `coreDirectory` | Folder to search first for the `xray` and `sing-box` executables. A core that is not there is taken from the app | none |
| `dataDirectory` | Folder for settings, geo data and core caches | a folder of the current user; see [section 20](#security) |
| `elevationPrompt` | macOS: text of the password prompt in VPN mode | an English sentence with the name of the app |

```dart
await box.initialize(
  desktop: const DesktopOptions(
    elevationPrompt: 'Example VPN needs your password to start the tunnel.',
  ),
);
```

<a id="macos-setup"></a>
### macOS

- **Size.** The default is a universal app for Apple silicon and Intel. The cores
  then have about 67 MB (Xray) and 151 MB (sing-box). `--arch arm64` halves this,
  but the cores then do not run on Intel Macs.
- **Signing.** A build phase signs the cores with the identity of your app and
  with the hardened runtime. You do not need to do anything. A Developer ID
  signature and notarization have not been tested.
- **App Sandbox.** New Flutter projects have the App Sandbox switched on. Inside
  it, only proxy mode without the system proxy works, and VPN mode fails with
  `unsupported`. For VPN mode and the system proxy, set
  `com.apple.security.app-sandbox` to `false` in
  `macos/Runner/DebugProfile.entitlements` and
  `macos/Runner/Release.entitlements`. Such an app cannot be published in the Mac
  App Store.
- **Keeping the sandbox.** Add `com.apple.security.network.client` and
  `com.apple.security.network.server` with the value `true` to both files. In the
  app, select `VpnMode.proxy` and set `ConfigOptions.systemProxy` to `false`.
- **No network extension.** The app needs no Network Extensions entitlement and
  no packet tunnel target on macOS.

<a id="windows-setup"></a>
### Windows

- The tool also adds `wintun.dll`, which VPN mode needs, and `libcronet.dll` of
  sing-box. They are next to the cores.
- VPN mode shows the User Account Control prompt.
- Nothing has run on Windows yet. Test proxy mode, the system proxy and VPN mode
  yourself before you release an app.

<a id="linux-setup"></a>
### Linux

- **To run the tool**, you need `unzip`.
- **The C library.** The official sing-box needs glibc. It does not run on Alpine
  Linux.
- **VPN mode** starts the core with `pkexec`, which asks for a password. It is in
  the package `polkit`, or `policykit-1` on some systems.
- **VPN mode without a prompt.** Give the cores the right to create a tunnel, for
  example in the install script of your package:

  ```bash
  sudo setcap cap_net_admin,cap_net_raw+ep <app folder>/cores/xray
  sudo setcap cap_net_admin,cap_net_raw+ep <app folder>/cores/sing-box
  ```

  Every user of the computer can then start these cores with this right. The
  package reads the right with the program `getcap`, which it looks for in the
  `PATH`, in `/usr/sbin` and in `/sbin`. If it finds none, `pkexec` is used. With Xray, the system may still ask for
  permission to change the DNS settings.
- **Xray in VPN mode needs systemd-resolved** and its program `resolvectl`. Some
  systems, such as Debian, do not install it by default. Without it, the start
  fails with a message that names sing-box as the alternative. sing-box does not
  need it.
- **AppImage.** The files in a mounted AppImage can be read by its user only.
  `pkexec` therefore probably cannot start the cores in it. This was not tested.
  Prefer a deb, rpm or tar package.

<a id="core-licences"></a>
### Licences of the cores

sing-box is licensed under GPL-3.0-or-later, and Xray-core under MPL-2.0. The MIT
licence of this package does not change that. When you distribute an app with a
core, on any platform, you must comply with the licence of that core. Check this
before you publish, above all for sing-box: the GPL also has rules about the
source code that you must offer.

On desktop, the tool adds the licence files to the app, as `LICENSE-xray`,
`LICENSE-sing-box` and, on Windows, `LICENSE-Wintun`. They are in
`Contents/Resources` on macOS and in `cores` on Windows and Linux. On Android and
iOS, add them yourself.

<a id="initialisation"></a>
## 7. Initialisation

Call `initialize` once, before any other method.

```dart
import 'package:v2ray_box/v2ray_box.dart';

final box = V2rayBox();

await box.initialize(
  notification: const NotificationOptions(stopButtonText: 'Disconnect'),
  android: const AndroidOptions(quickSettingsTile: true),
  ios: const IosOptions(onDemand: true),
);
```

`V2rayBox()` always returns the same object. `V2rayBox.instance` is that object
too. It is safe to call `initialize` again.

| Parameter | Saved between app starts | Content |
|---|---|---|
| `notification` | Yes. Leave it out to keep the saved value | Notification on Android |
| `options` | Yes. Leave it out to keep the saved value | `ConfigOptions`; see [section 15](#configuration-options) |
| `android` | No. Pass it on every start | `AndroidOptions` |
| `ios` | No. Pass it on every start | `IosOptions` |
| `desktop` | No. Pass it on every start | `DesktopOptions` |

`NotificationOptions` (Android):

| Field | Default | Meaning |
|---|---|---|
| `title` | the profile name | Title of the notification |
| `stopButtonText` | "Stop" | Label of the stop button |
| `iconName` | the app icon | Name of a drawable resource, without extension |
| `showSpeed` | `true` | Show the current speed in the text |

`setNotificationOptions` changes them later.

`AndroidOptions`:

| Field | Default | Meaning |
|---|---|---|
| `startOnBoot` | `false` | Reconnect with the last connection after the device starts |
| `quickSettingsTile` | `false` | Offer a Quick Settings tile that toggles the last connection |
| `askNotificationPermission` | `true` | Ask for the notification permission on Android 13 and later when a connection starts. Set it to `false` if your app asks by itself |

`IosOptions`:

| Field | Default | Meaning |
|---|---|---|
| `appGroup` | `V2rayBoxAppGroup` in `Info.plist` | App Group shared with the extensions |
| `xrayTunnelBundleId`, `singboxTunnelBundleId` | found in the app | Bundle identifiers of the extensions |
| `vpnDescription` | the display name of the app | Name of the VPN in the Settings app |
| `onDemand` | `false` | Let iOS bring the tunnel back by itself |
| `killSwitch` | `false` | Block traffic when the tunnel is down |

The saved settings of the connection have their own methods:

| Setting | Default | Methods |
|---|---|---|
| Core | `CoreEngine.xray` | `getCoreEngine`, `setCoreEngine` |
| Mode | `VpnMode.vpn` on Android and iOS, `VpnMode.proxy` on macOS, Windows and Linux | `getServiceMode`, `setServiceMode` |
| Options | `ConfigOptions()` | `configOptions`, `setConfigOptions` |

They apply from the next connection on. Call `restart` to apply new options to
the running connection.

To see what the current device can do, ask `getCoreInfo`:

```dart
final info = await box.getCoreInfo();
print('Xray: ${info.xray.available}, ${info.xray.version}');
print('sing-box: ${info.singbox.available}, ${info.singbox.version}');

if (!info.supports(PlatformCapability.vpn)) {
  await box.setServiceMode(VpnMode.proxy);
}
```

| Capability | Meaning |
|---|---|
| `PlatformCapability.vpn` | VPN mode works |
| `PlatformCapability.proxy` | Proxy mode works |
| `PlatformCapability.perApp` | Per-app proxy works |
| `PlatformCapability.systemProxy` | The package can set the proxy of the operating system |
| `PlatformCapability.auxXray`, `PlatformCapability.auxSingbox` | A second instance of this core can run for delay tests |

If your app ships one core only, select it with `setCoreEngine` and do not show
a core setting to the user.

<a id="profiles"></a>
## 8. Profiles

A `ProxyProfile` describes one server. It does not depend on a core.

### Reading a share link

```dart
final profile = ProxyProfile.parse(link); // throws FormatException
print('${profile.name}: ${profile.protocol.displayName}');
print('${profile.address}:${profile.port}');

final maybe = ProxyProfile.tryParse(link); // null instead of an error
```

| Protocol | Schemes | Form | Default port |
|---|---|---|---|
| VLESS | `vless` | `vless://uuid@host:port?...#name` | none |
| VMess | `vmess` | `vmess://` with Base64 JSON, or `vmess://uuid@host:port?...#name` | none |
| Trojan | `trojan` | `trojan://password@host:port?...#name` | 443 |
| Shadowsocks | `ss` | `ss://base64(method:password)@host:port?plugin=...#name`, and the older form that is all Base64 | none |
| Hysteria2 | `hysteria2`, `hy2` | `hy2://password@host:port?...#name` | 443 |
| Hysteria 1 | `hysteria`, `hy` | `hysteria://host:port?auth=...#name` | 443 |
| TUIC v5 | `tuic` | `tuic://uuid:password@host:port?...#name` | 443 |
| WireGuard | `wireguard`, `wg` | `wireguard://privatekey@host:port?publickey=...&address=...#name` | 51820 |
| SSH | `ssh` | `ssh://user:password@host:port?pk=...&hk=...#name` | 22 |
| SOCKS | `socks`, `socks4`, `socks4a`, `socks5`, `socks5h` | `socks://user:password@host:port#name`; the user part may be Base64 | none |
| HTTP proxy | `http`, `https` | `https://user:password@host:port#name`, without a path | none |
| AnyTLS | `anytls` | `anytls://password@host:port?...#name` | 443 |
| Naive | `naive`, `naive+https`, `naive+quic` | `naive+https://user:password@host:port#name` | 443 |
| Snell | `snell` | `snell://psk@host:port?version=...#name` | none |
| MASQUE | `masque` | `masque://host:port?...#name` | 443 |

An `http` or `https` link without a port, or with a path, is a web address and
is refused.

Common parameters:

| Parameter | Meaning |
|---|---|
| `type` | Transport: `tcp`, `ws`, `grpc`, `httpupgrade`, `xhttp`, `kcp`, `http`, `quic` |
| `security` | `none`, `tls` or `reality` |
| `sni`, `alpn`, `fp` | TLS server name, protocols and browser fingerprint |
| `pbk`, `sid`, `spx`, `pqv` | REALITY public key, short ID, spider path and ML-DSA-65 key |
| `insecure` or `allowInsecure` | Skip certificate verification |
| `pcs`, `vcn` | Accepted certificate hashes and certificate names (Xray only) |
| `ech` | Encrypted Client Hello |
| `host`, `path`, `serviceName`, `mode`, `extra` | Transport settings |
| `fm` | Xray `finalmask` object as JSON |
| `mport`, `hop-interval` | Port hopping of Hysteria |
| `plugin` | Shadowsocks plugin |

Upper and lower case, `-` and `_` make no difference in parameter names.

### Creating a profile in code

```dart
const server = ProxyProfile(
  protocol: ProxyProtocol.vless,
  name: 'My server',
  address: 'example.com',
  port: 443,
  username: '00000000-0000-0000-0000-000000000000',
  transport: TransportSettings(type: TransportType.ws, path: '/ws'),
  tls: TlsSettings(security: TlsSecurity.tls, serverName: 'example.com'),
);
final shareLink = server.toLink();
```

Values that belong to one protocol only are in `options`. The class
`ProfileOption` has the names of the keys, for example `ProfileOption.flow` and
`ProfileOption.method`.

### Storing profiles

The package does not store a list of servers. That is the task of your app. Use
`toJson` and `ProxyProfile.fromJson`. They keep everything, also what a share link
cannot carry, such as a chain of servers.

`toLink` throws `UnsupportedError` for `ProxyProtocol.custom` and
`ProxyProtocol.shadowtls`, which have no link format.

Profiles contain passwords and keys, so store them in a safe place.
`ProxyProfile.toString` leaves the credentials out.

### Reading many profiles

```dart
final found = ProxyProfile.parseAll(text);
```

`parseAll` accepts share links with one link per line, the same text in Base64,
a sing-box configuration, an Xray configuration, and a list of Xray
configurations. It skips entries that it cannot read.

From a core configuration, it takes the server, the transport and the security
settings. Local tuning, such as `sockopt` or `multiplex`, is dropped. An
outbound that a `ProxyProfile` cannot describe becomes a profile with the
protocol `ProxyProtocol.custom`. It runs only on the core it was written for.

Clash YAML files, WireGuard `.conf` files and `ssr://` links are not supported.

### Core JSON

To run a complete core configuration without change, see
[section 10](#raw-json). To see the configuration that the package would create:

```dart
final json = box.buildConfig([profile], engine: CoreEngine.singbox);
```

`checkConfigJson` asks the core whether a configuration is valid. An empty text
means that it is valid.

```dart
final problem = await box.checkConfigJson(json);
if (problem.isNotEmpty) print(problem);
```

On iOS, this needs the [optional step](#ios-aux-core) of the setup and works
with sing-box only.

<a id="protocol-support"></a>
## 9. Protocol and transport support

```dart
if (!profile.supports(CoreEngine.xray)) {
  print(profile.unsupportedReason(CoreEngine.xray));
}
```

A connection with a server that the selected core cannot run fails immediately with
the code `unsupported`. The message names the reason, and usually the core that
works.

### Protocols

| Protocol | Xray | sing-box | Notes |
|---|---|---|---|
| VLESS | Yes | Yes | |
| VLESS with Vision flow | Yes | Yes | |
| VLESS with encryption (ML-KEM-768) | Yes | No | |
| VMess | Yes | Yes | |
| Trojan | Yes | Yes | |
| Shadowsocks, AEAD and 2022 ciphers | Yes | Yes | |
| Shadowsocks with a transport or TLS | Yes | No | |
| Shadowsocks with simple-obfs in HTTP mode | Yes | Yes | |
| Shadowsocks with v2ray-plugin or ShadowTLS | No | Yes | |
| Hysteria2 | Yes | Yes | Including Salamander, Gecko and port hopping |
| Hysteria 1 | No | Yes | |
| TUIC v5 | No | Yes | |
| WireGuard | Yes | Yes | sing-box: see the note below |
| SSH | No | Yes | |
| SOCKS5 | Yes | Yes | |
| SOCKS4, SOCKS4a | No | Yes | |
| HTTP and HTTPS proxy | Yes | Yes | |
| AnyTLS | No | Yes | |
| Snell v4, v6 | No | Yes | |
| Naive | No | Yes | Not tested. The sing-box build for Android does not contain it |
| MASQUE | Yes | No | The WARP variant was only checked by the core, without traffic |
| AmneziaWG | No | No | |

Note on WireGuard with sing-box: in the tests on macOS, it did not complete a
handshake with a server on the same Mac unless the traffic went through a
`direct` detour. The cause is not known. Test it with a remote server on iOS and macOS before you
rely on it.

### Transports

| Transport | Link value | Xray | sing-box |
|---|---|---|---|
| TCP (raw) | `tcp` | Yes | Yes |
| TCP with HTTP header | `tcp` and `headerType=http` | Yes | Yes, but not together with TLS |
| WebSocket | `ws` | Yes | Yes |
| gRPC | `grpc` | Yes | Yes |
| HTTPUpgrade | `httpupgrade` | Yes | Yes |
| XHTTP | `xhttp` | Yes | No |
| mKCP | `kcp` | Yes | No |
| HTTP/2 | `http` or `h2` | No, removed from Xray | Yes |
| QUIC | `quic` | No, removed from Xray | Yes |

### Security

| Feature | Xray | sing-box |
|---|---|---|
| TLS | Yes | Yes |
| REALITY | Yes, over TCP, XHTTP and gRPC | Yes |
| REALITY with ML-DSA-65 key (`pqv`) | Yes | No |
| uTLS fingerprint (`fp`) | Yes | Yes. A fingerprint that sing-box does not know becomes `chrome` |
| Encrypted Client Hello (`ech`) | Yes | Yes |
| Skip certificate verification (`insecure=1`) | No, removed from Xray | Yes |
| Accepted certificate hashes or names (`pcs`, `vcn`) | Yes | No |
| VLESS without encryption, or Trojan without TLS, to a public address | No, refused by Xray | Yes |

sing-box is refused in the cases where it would silently skip a security check
that the link asks for.

<a id="connecting"></a>
## 10. Connecting

### One server

```dart
if (!await box.checkVpnPermission() && !await box.requestVpnPermission()) {
  return; // the user refused
}
try {
  await box.connect(link, name: 'My server');
} on V2rayBoxException catch (e) {
  print('${e.code}: ${e.message}');
}
```

On Android, ask for the VPN permission before a connection in VPN mode. Without
it, `connect` fails with `permission_denied`. Proxy mode does not need it. iOS
shows its dialog when you ask, or at the first connection. It also needs the
permission in proxy mode. On desktop, both methods always return `true`. The
system asks for administrator rights when a connection in VPN mode starts, and a
refusal arrives as the alert `elevation_denied`.

`connect` returns when the platform has accepted the request, not when the
connection is up. Watch the status for the result, and the alerts for a failure
that happens later. See [section 11](#observation).

`connectProfile` does the same with a `ProxyProfile`:

```dart
await box.connectProfile(profile, engine: CoreEngine.singbox);
```

`engine` is optional in all connect methods. Without it, the saved core is used.

### A chain of two servers

```dart
await box.connectProfile(exitServer, detour: entryServer);
```

The device connects to `entryServer`, and from there to `exitServer`. The
selected core must support both.

### Several servers

```dart
await box.connectProfiles(
  profiles,
  group: OutboundGroupType.urlTest,
  name: 'Fastest server',
);
```

| Group | Behaviour | Xray | sing-box |
|---|---|---|---|
| `urlTest` (default) | Uses the fastest server and tests all of them regularly | Yes | Yes |
| `selector` | Uses the server that you choose with `selectOutbound` | No | Yes |
| `loadBalance` | Spreads connections over all servers | Yes | No |

The selected core must support every server in the list.
`connectionTestUrl` and `connectionTestInterval` in `ConfigOptions` control the
tests. See also [section 18](#server-groups).

<a id="raw-json"></a>
### A complete core configuration

```dart
await box.connectWithJson(configJson, name: 'Custom');
```

The core is detected from the JSON. Pass `engine` to set it yourself. The package adds only
what is missing:

- a tunnel inbound in VPN mode
- a local proxy port, if there is none
- the parts that the traffic counters need

It does not change anything else, with one exception: on Android, the `tun` inbound of a
sing-box configuration is removed, because a child process cannot open it. The
DNS and routing parts of `ConfigOptions` do not apply to your configuration.

The login from `proxyUsername` and `proxyPassword` applies only to a local port
that the package adds. An inbound in your configuration keeps its own settings.
The package does not know the login of such an inbound:

- `pingConnected`, and downloads through the connection, do not work if your
  inbound requires a login.
- On Android with sing-box in VPN mode, the tunnel sends its traffic to your
  SOCKS or mixed inbound. This inbound must not require a login.
- On desktop, set `ConfigOptions.systemProxy` to `false` if your inbound requires
  a login.

For a sing-box configuration on Android, note two more things:

- The DNS server type `local` does not work in a child process. Use a server
  with an address, such as `{"type": "udp", "server": "1.1.1.1"}`.
- In VPN mode, DNS requests of the device arrive at the local port like other
  traffic. The package does not add a DNS rule to your configuration. Add a
  route rule with the action `hijack-dns` if the `dns` section of your
  configuration should answer them.

### Replacing, restarting, disconnecting

Calling a connect method during a connection replaces it. You do not need to
disconnect first. On Android, the old tunnel stays up until the new one replaces
it.

```dart
await box.restart(); // the same servers, with the current options and mode
await box.disconnect();
```

`restart` also works after the connection ended. It throws `start_failed` when
there was no connection yet.

### After the app was closed

On Android and iOS, a connection continues when the app is closed. After the next start,
`initialize` finds it again. Then `watchStatus`, `watchStats`,
`pingConnected` and the group methods work as before. `getActiveConnection`
returns what is running: the core, the mode, the servers, the local ports and the
start time. The app does not need to save them.

```dart
await box.initialize();
final active = await box.getActiveConnection();
if (active != null) {
  print('Still connected: ${active.name}, since ${active.startedAt}');
}
```

On desktop, the connection ends together with the app. The last connection is
saved, so `restart` can start it again after the next `initialize`.

<a id="observation"></a>
## 11. Status, traffic, alerts and logs

```dart
final subscriptions = [
  box.watchStatus().listen((status) => print('Status: ${status.name}')),
  box.watchStats().listen(
    (s) => print('${s.formattedUplink} up, ${s.formattedDownlink} down'),
  ),
  box.watchAlerts().listen((alert) => print('${alert.type}: ${alert.message}')),
  box.watchLogs().listen((entry) => print(entry.message)),
];
```

Cancel the subscriptions when you no longer need them.

**Status.** `watchStatus` sends the current status first, then every change:
`stopped`, `starting`, `started`, `stopping`. A start that fails goes from
`starting` to `stopped` and sends an alert.

**Traffic.** `watchStats` sends one value per second during a connection.
Speeds are in bytes per second. `uplinkTotal` and `downlinkTotal` count from the
start of the connection. When a reading fails, no value is sent. `connectionsIn`
and `connectionsOut` stay 0 on platforms and cores that do not report them.

`getTotalTraffic` returns the traffic of all connections since the last
`resetTotalTraffic`. If the system ends the process, up to 10 seconds of traffic
are not counted on Android, up to 60 seconds on iOS, and up to 30 seconds on
desktop. With VLESS, Xray does not count the header of a request, so small
requests can show 0 bytes up.

**Logs.** `getLogs` returns the last lines, at most 500. `clearLogs` empties
the log. The live stream then sends one entry with `cleared` set to `true`.
`ConfigOptions.logLevel` controls how much the core writes.

**Alerts.** An alert has a fixed `type` and a `message` for developers. The
message is usually the text of the core. The names are in `VpnAlertType`:

| Type | Meaning | What to do |
|---|---|---|
| `permission_denied` | The user has not allowed the VPN, or has withdrawn the permission | Call `requestVpnPermission` |
| `core_missing` | The selected core is not in the app | Add the core, or select the other one |
| `invalid_config` | The core refused the configuration | Read the message and the log |
| `start_failed` | The core or the tunnel did not start | Read the message and the log |
| `core_crashed` | The core ended during a connection | Offer to connect again |
| `revoked` | Another VPN app took over, or the user withdrew the VPN in the system settings (Android) | Show it as disconnected |
| `elevation_denied` | The user refused administrator rights (desktop, VPN mode) | Offer proxy mode |
| `unknown` | An alert without a known name. On Linux and in the macOS App Sandbox also: the system proxy cannot be set, but the connection works | Show the message |

<a id="errors"></a>
## 12. Errors

Methods that act throw `V2rayBoxException`. `code` is one of the constants in
`V2rayBoxErrorCode`. `message` is meant for a developer or a log.

| Code | Meaning |
|---|---|
| `unsupported` | This platform or this core does not have the feature, or the core cannot run this server |
| `core_missing` | The selected core is not in the app |
| `permission_denied` | The VPN permission is missing |
| `invalid_config` | A link, an option or a configuration is not valid, or geo data is missing |
| `start_failed` | The core or the tunnel did not start, or there is no connection |
| `elevation_denied` | The user refused administrator rights (desktop, VPN mode). Arrives as an alert |
| `busy` | The one place for a second core is in use |
| `network` | A download failed: a subscription or geo data |

`ProxyProfile.parse` throws `FormatException` instead.

A problem can appear in two ways. What is known immediately, such as a missing core,
is thrown by the connect method. What happens later, such as a core that
stops, arrives as an alert. Handle both.

<a id="delay-tests"></a>
## 13. Delay tests

```dart
final delay = await box.ping(link); // milliseconds, or -1

final results = box.watchPingResults().listen(
  (r) => print('${r.profile.name}: ${r.delay}'),
);
final delays = await box.pingAll(links, timeout: 5000);
await results.cancel();

await box.pingAll(links, mode: PingMode.tcp);
await box.pingProfiles(profiles);
final current = await box.pingConnected();
```

| Mode | What it measures |
|---|---|
| `PingMode.real` (default) | One HTTP request through the proxy server |
| `PingMode.tcp` | The time to open a TCP connection to the server. It is quick, but it does not show whether the proxy works |

Where no core inside the app can run a server (on iOS, a server that only Xray
supports), `PingMode.real` measures the TCP connection instead.

| Parameter | Default | Meaning |
|---|---|---|
| `timeout` | `7000` | Milliseconds per server |
| `concurrency` | `10` | Servers tested at the same time (`pingAll`, `pingProfiles`) |

The real test starts a second core next to the connection. It works with and
without a running connection. It uses the selected core if that core can run the
server, and the other core if not. If no core can be used, the package measures
the TCP time instead.

A TCP test always returns -1 for servers that use UDP only: Hysteria, Hysteria2,
TUIC, WireGuard, mKCP, QUIC, and MASQUE or Naive over QUIC.

| Platform | Real test |
|---|---|
| Android | With each core that is in the app |
| iOS | With sing-box, after the [optional step](#ios-aux-core). Otherwise TCP only |
| Desktop | With each core that is in the app |

On desktop in VPN mode, the test requests of Xray probably go through the running
connection, and the delay then includes it. This was not checked. sing-box tests
bind to the network interface instead.

`pingConnected` measures one request through the running connection. It returns
-1 when there is none. `ConfigOptions.connectionTestUrl` is the address that all
real tests request.

<a id="subscriptions"></a>
## 14. Subscriptions

```dart
final sub = await box.fetchSubscription('https://example.com/sub/token');
print('${sub.title}: ${sub.profiles.length} servers');

final usage = sub.userInfo;
if (usage != null) {
  print('Remaining bytes: ${usage.remaining ?? 'no limit'}');
  print('Expires: ${usage.expire ?? 'never or unknown'}');
}
```

| Parameter | Default | Meaning |
|---|---|---|
| `userAgent` | `v2ray_box/2.0` | Some providers choose the format by this value |
| `timeout` | 20 seconds | Time limit of the whole download |
| `throughProxy` | `false` | Use the running connection, if there is one |

| Field | Source |
|---|---|
| `profiles` | The servers that could be read |
| `title` | `profile-title`, or the file name |
| `updateInterval` | `profile-update-interval` |
| `userInfo` | `subscription-userinfo`: `upload`, `download`, `total`, `expire`, `remaining` |
| `supportUrl`, `webPageUrl` | `support-url`, `profile-web-page-url` |

The accepted formats are those of `ProxyProfile.parseAll` in
[section 8](#profiles). If your app downloads the text itself, use
`Subscription.parse(body, headers: headers)` with header names in lower case.

The package does not store subscriptions and does not update them by itself. A
failed download throws an error with the code `network`. The message never
contains the address, because subscription addresses are secret.

<a id="configuration-options"></a>
## 15. Configuration options

`ConfigOptions` controls the configurations that the package creates. It cannot
be changed after it is created; make a copy with `copyWith`.

```dart
await box.setConfigOptions(
  box.configOptions.copyWith(
    logLevel: LogLevel.info,
    dns: const DnsOptions(remote: 'https://1.1.1.1/dns-query'),
    fragment: const FragmentOptions(enabled: true),
  ),
);
await box.restart(); // only when connected
```

### General

| Option | Default | Cores | Meaning |
|---|---|---|---|
| `logLevel` | `LogLevel.warning` | both | `debug`, `info`, `warning`, `error` or `none` |
| `ipv6Mode` | `Ipv6Mode.disable` | both | `disable`, `preferIpv4`, `preferIpv6` or `only` |
| `sniffing` | `true` | both | Read the destination name from HTTP, TLS and QUIC traffic, so that domain rules also work for apps that connect to an IP address |
| `sniffRouteOnly` | `false` | Xray | Use that name only for routing, and keep the original address |
| `connectionTestUrl` | `https://www.gstatic.com/generate_204` | both | Address for delay tests and `urlTest` groups. sing-box groups need `https` |
| `connectionTestInterval` | 10 minutes | both | How often a group tests its servers |

**IPv6 traffic in VPN mode.** With `Ipv6Mode.disable`, the default, only IPv4 goes
through the tunnel. What happens to IPv6 traffic depends on the platform:

| Platform | Xray | sing-box |
|---|---|---|
| Android | Blocked by Android | Blocked by Android |
| iOS | Enters the tunnel and is refused there | Depends on sing-box |
| macOS | **Goes around the tunnel** | **Goes around the tunnel** |
| Windows | Blocked by a Windows filter that the configuration asks Xray to add | Blocked while `TunOptions.strictRoute` is on (default) |
| Linux | **Goes around the tunnel** | Blocked while `TunOptions.strictRoute` is on (default) |

The rows for iOS and desktop come from the source code and the documentation of
the cores. They have not been tested. "Goes around the tunnel" means that on a
network with IPv6, websites can see the real IPv6 address of the user. For VPN
mode on desktop, choose `Ipv6Mode.preferIpv4`, so that IPv6 goes through the
tunnel as well:

```dart
await box.setConfigOptions(
  box.configOptions.copyWith(ipv6Mode: Ipv6Mode.preferIpv4),
);
```

This setting has not been tested in a network with IPv6 either.

### Local ports and sharing

| Option | Default | Cores | Meaning |
|---|---|---|---|
| `socksPort` | `2080` | both | SOCKS5 port. With sing-box, this port also accepts HTTP proxy requests |
| `httpPort` | `2081` | Xray | HTTP proxy port |
| `allowLan` | `false` | both | Open the ports for other devices in the network |
| `proxyUsername`, `proxyPassword` | empty | both | Login for the ports |
| `systemProxy` | `true` | both | Desktop, proxy mode: set the proxy of the operating system during a connection. Cannot be combined with `proxyUsername` |

The value 0 selects a free port for each connection. Read the chosen number from
`getActiveConnection`.

When you set `allowLan`, set a user name and a password as well. Otherwise
everybody in the network can use the connection.

```dart
await box.setConfigOptions(
  box.configOptions.copyWith(
    allowLan: true,
    proxyUsername: 'user',
    proxyPassword: 'a long password',
    systemProxy: false, // needed on desktop in proxy mode
  ),
);
```

On desktop in proxy mode, a login and `systemProxy` exclude each other, because
operating systems do not pass such a login on reliably. `systemProxy` is on by
default. With both, the connect methods throw `unsupported`. If you set it to
`false`, programs must be pointed at the local ports by hand.

### Routing

`routing` takes a `RoutingOptions` object. Both cores honour all of it.

| Option | Default | Needs geo data | Meaning |
|---|---|---|---|
| `bypassLan` | `true` | No | Send private and link-local addresses directly |
| `directRegion` | none | Yes | Send one country directly: `ir`, `cn`, `ru` or another two-letter code |
| `blockAds` | `false` | Yes | Block advertising domains |
| `blockQuic` | `false` | No | Block UDP port 443, so that browsers use TCP |
| `rules` | empty | Only with `geosite:` or `geoip:` | Your own rules |

The order is: `blockQuic`, your own rules, `bypassLan`, `blockAds`,
`directRegion`. The first match decides. Everything else goes through the proxy.

```dart
await box.setConfigOptions(
  box.configOptions.copyWith(
    routing: const RoutingOptions(
      directRegion: 'ir',
      blockAds: true,
      rules: [
        RoutingRule(
          name: 'Company network',
          target: RouteTarget.direct,
          domains: ['company.example', 'full:vpn.example.com'],
        ),
        RoutingRule(
          name: 'No torrents',
          target: RouteTarget.block,
          protocols: ['bittorrent'],
        ),
      ],
    ),
  ),
);
```

Fields of `RoutingRule`:

| Field | Values |
|---|---|
| `target` | `RouteTarget.proxy`, `RouteTarget.direct` or `RouteTarget.block` |
| `domains` | `example.com` matches the domain and its subdomains. Prefixes: `full:`, `keyword:`, `regexp:`, `geosite:` |
| `ips` | Addresses, ranges such as `10.0.0.0/8`, `private`, or `geoip:` with a country code |
| `ports` | `443` or `1000-2000` |
| `network` | `tcp` or `udp`; both when it is not set |
| `protocols` | `http`, `tls`, `quic`, `bittorrent`. Needs `sniffing` |
| `name`, `enabled` | A label for your app, and a switch |

A rule matches when a domain or an address matches. Ports, network and protocols
narrow it further.

In VPN mode, `bypassLan` keeps private addresses out of the tunnel on Android
and iOS, with both cores, so the core never sees this traffic. Set it to `false` if your own
rules must apply to private addresses.

To clear `directRegion` with `copyWith`, pass an empty text.

### DNS

`dns` takes a `DnsOptions` object.

| Option | Default | Meaning |
|---|---|---|
| `remote` | `https://8.8.8.8/dns-query` | Resolver for names that go through the proxy. It is reached through the proxy |
| `direct` | `1.1.1.1` | Resolver for the name of the proxy server and for names that go directly. It must be an IP address |
| `fakeDns` | `false` | Answer with placeholder addresses, so that the proxy resolves the names. VPN mode only |

| Form of an address | Xray | sing-box |
|---|---|---|
| `8.8.8.8` | Yes | Yes |
| `tcp://8.8.8.8` | Yes | Yes |
| `https://8.8.8.8/dns-query` | Yes | Yes |
| `tls://8.8.8.8` | No | Yes |

### TLS fragment and noise

These options make it harder for a network filter to recognise a connection.
`fragment` takes a `FragmentOptions` object.

| Option | Default | Cores | Meaning |
|---|---|---|---|
| `enabled` | `false` | both | Split the first TLS message |
| `packets` | `tlshello` | Xray | What to split: `tlshello`, or a range of packets such as `1-3` |
| `length` | `50-100` | Xray | Size of the pieces in bytes |
| `delay` | `10-20` | Xray | Pause between the pieces in milliseconds |
| `noise` | `false` | Xray | Send random packets before the first UDP packet of Hysteria2, WireGuard and mKCP |
| `noiseLength` | `10-20` | Xray | Size of these packets in bytes |
| `noiseDelay` | `10-16` | Xray | Pause after such a packet in milliseconds |

sing-box chooses sizes and pauses itself, and it cannot split the first message
of REALITY. `noise` works without `enabled`. If a link has its own `fm`
parameter, Xray uses that and ignores these options.

### Mux

Mux carries several connections over one. `mux` takes a `MuxOptions` object.

| Option | Default | Cores | Meaning |
|---|---|---|---|
| `enabled` | `false` | both | Switch mux on |
| `maxStreams` | `8` | both | Connections over one real connection |
| `protocol` | `h2mux` | sing-box | `h2mux`, `smux` or `yamux` |
| `padding` | `false` | sing-box | Add padding |

The two cores use different methods. sing-box needs a sing-box server with
multiplex switched on. Xray needs an Xray or V2Ray server.

| Core | Used for |
|---|---|
| Xray | VLESS and VMess, but not over XHTTP. With the Vision flow, only UDP |
| sing-box | VLESS, VMess, Trojan and Shadowsocks, but not with the Vision flow |

For other servers, the option has no effect.

### Tunnel

`tun` takes a `TunOptions` object. It applies in VPN mode.

| Option | Default | Cores | Meaning |
|---|---|---|---|
| `mtu` | `1500` | both | Packet size of the tunnel |
| `stack` | `TunStack.mixed` | sing-box | `mixed`, `system` or `gvisor`. No effect on Android |
| `strictRoute` | `true` | sing-box, on Windows and Linux | Stop traffic from passing around the tunnel |

<a id="per-app-proxy"></a>
## 16. Per-app proxy

Android only, in VPN mode. Other platforms ignore the setting.

```dart
final apps = await box.getInstalledApps();
print(apps.map((app) => app.name).join(', '));

await box.setPerAppProxyList(
  ['com.android.chrome'],
  PerAppProxyMode.include,
);
await box.setPerAppProxyMode(PerAppProxyMode.include);
await box.restart(); // only when connected
```

| Mode | Behaviour |
|---|---|
| `off` (default) | All apps use the tunnel |
| `include` | Only the listed apps use the tunnel |
| `exclude` | All apps except the listed ones use the tunnel |

`include` and `exclude` each have their own list. `getAppIcon` returns the icon
of an app as a PNG in Base64.

If the mode is `include` and none of the listed apps is installed, all apps use
the tunnel, and the log says so.

<a id="geo-data"></a>
## 17. Geo data

`directRegion`, `blockAds`, and rules with `geosite:` or `geoip:` need lists of
domains and addresses. The default options do not need them.

**Xray** reads two files, `geoip.dat` and `geosite.dat`. Download them before you connect
with such an option. Otherwise the connection fails with `invalid_config`. On
desktop, the official release of Xray contains both files, and `initialize`
installs them if there are none yet. There, `update` is only needed for newer
files.

```dart
if (!await box.geoAssets.isInstalled()) {
  await box.geoAssets.update();
}
for (final file in await box.geoAssets.status()) {
  print('${file.name}: ${file.size} bytes, ${file.updatedAt}');
}
```

`update` uses the running connection if there is one. Pass
`throughProxy: false` to download directly. A running core reads new files after a restart.

The files come from
[Loyalsoldier/v2ray-rules-dat](https://github.com/Loyalsoldier/v2ray-rules-dat).
`setSources` changes the addresses, and `setSources(null)` restores them:

```dart
await box.geoAssets.setSources({
  'geoip.dat': 'https://example.com/geoip.dat',
});
```

**sing-box** does not use these files. It downloads the lists it needs through
the proxy when it starts, and keeps them. If a list was never downloaded and the
server cannot be reached, sing-box does not start.

<a id="server-groups"></a>
## 18. Server groups

With sing-box, you can inspect a running group and change it.

```dart
await box.connectProfiles(
  profiles,
  group: OutboundGroupType.selector,
  engine: CoreEngine.singbox,
);
```

When the status is `started`:

```dart
final groups = await box.getOutboundGroups();
for (final group in groups) {
  await box.urlTestGroup(group.tag);
}
for (final group in await box.getOutboundGroups()) {
  print('${group.tag} uses ${group.selected}');
  for (final item in group.items) {
    print('${item.name} (${item.type}): ${item.delay} ms');
  }
  if (group.isSelectable) {
    await box.selectOutbound(group.tag, group.items.last.tag);
  }
}
```

`urlTestGroup` returns when the new delays are stored.
The group that `connectProfiles` creates has the tag `proxy`. A delay of -1
means that there is no result.

With Xray, `getOutboundGroups` returns an empty list, because Xray chooses the
server by itself. `selectOutbound` and `urlTestGroup` throw an error with the
code `unsupported`.

<a id="platform-behaviour"></a>
## 19. Platform behaviour

### Android

- **Your own app is outside the tunnel.** In VPN mode, requests that your app
  makes go directly to the network, not through the proxy. The cores run as part of the app, and
  their traffic must not return into the tunnel. Use the local port if a request
  of your app has to go through the proxy.
- **Notification.** A connection shows a notification with a stop button. To
  translate its texts, declare the strings `v2ray_box_channel`,
  `v2ray_box_connecting`, `v2ray_box_connected` and `v2ray_box_stop` in your
  app.
- **Start after boot.** With `AndroidOptions(startOnBoot: true)`, the last
  connection starts again after the device has started. In VPN mode, this needs
  the VPN permission from an earlier connection.
- **Always-on VPN.** The system settings "Always-on VPN" and "Block connections
  without VPN" work without code. They use the last connection, which must be in
  VPN mode.
- **Quick Settings tile.** With `AndroidOptions(quickSettingsTile: true)`, the
  user can add a tile that switches the last connection on and off. If there is
  no last connection or no permission, the tile opens the app.
- **Process end.** If Android ends the whole process, only always-on VPN brings
  the connection back.
- **Network change.** When the device moves between Wi-Fi and mobile data, open
  connections are closed, and apps connect again.

### iOS

Remember that none of this has run on a device yet; see
[section 2](#platform-status).

- **On demand.** With `IosOptions(onDemand: true)`, iOS starts the tunnel again
  whenever there is traffic, also after a crash or a restart of the device,
  until your app disconnects.
- **Kill switch.** With `IosOptions(killSwitch: true)`, all traffic must use the
  tunnel and is blocked when the tunnel is down. The local network stays
  reachable while `bypassLan` is on. iOS lifts the block when the user
  disconnects. Combine it with `onDemand` to come back after a crash.
- **Both options** apply to VPN mode only, from the next connection on.
- **Proxy mode** also shows the VPN symbol. The extension keeps the local ports
  open, but no traffic is sent into the tunnel.
- **Settings app.** The user can switch the VPN on in the Settings app. It then
  uses the last connection.
- **Memory.** iOS limits the memory of an extension. If a core exceeds the
  limit, iOS ends it, and your app gets the alert `core_crashed`. Memory use on
  a device has not been measured yet.
- **Core versions.** `getCoreInfo` knows the version of a core only after that
  core ran once, except for sing-box when it is linked into the app.

### Desktop

Not everything in this list has been tested. Nothing has run on Windows. On
macOS, VPN mode with its password dialog and the DNS change has never run. On
Linux, the prompt of `pkexec` has never been shown. See
[section 2](#platform-status).

- **The connection ends with the app.** A core never outlives the app, also when
  the app crashes or is killed.
- **System settings come back.** The package restores the system proxy, and on
  macOS the DNS servers, when the connection ends and when the app is killed.
  After a power failure, the next `initialize` restores them.
- **VPN mode needs administrator rights.** The system asks for them on every
  connect, every `restart` and every change of the server, because each one starts
  a new core. There is no prompt when the app itself runs as root or
  administrator, or on Linux when the core
  [has the right](#linux-setup) to create a tunnel.

  | System | Prompt |
  |---|---|
  | macOS | Password dialog. `DesktopOptions.elevationPrompt` sets the text |
  | Windows | User Account Control |
  | Linux | `pkexec` |

  If the user refuses, your app gets the alert `elevation_denied`, and the status
  returns to `stopped`. Automated tests cannot answer the prompt.
- **System proxy.** In proxy mode, the package sets the proxy of the operating
  system during a connection. Only programs that follow this setting use the
  proxy. Set `ConfigOptions.systemProxy` to `false` to switch this off.

  | System | What is changed |
  |---|---|
  | macOS | The proxy settings of all network services, such as Wi-Fi and Ethernet |
  | Windows | The proxy settings of the current user |
  | Linux | The proxy settings of GNOME (`gsettings`) and of KDE 5 and 6 (`kwriteconfig`) |

- **Linux without the settings of GNOME or KDE.** The capability
  `PlatformCapability.systemProxy` is missing. The connection starts, and an alert
  of the type `unknown` says that the system proxy was not set. Programs must be
  pointed at the local ports by hand.
- **macOS, DNS.** In VPN mode, the package sets the DNS servers of all network
  services during the connection. Otherwise requests to a DNS server in the local
  network would not enter the tunnel.
- **macOS, limits of the system proxy.** While another VPN is connected, macOS
  uses the proxy settings of that VPN, and the system proxy has no effect. If the
  earlier proxy had a password, it comes back without the password.

<a id="security"></a>
## 20. Security

### Where data is stored

| Platform | Last connection, with credentials | Settings |
|---|---|---|
| Android | Private app storage that is never part of a backup (`noBackupFilesDir/v2ray_box`) | The same folder |
| iOS | App Group container, marked as excluded from backups, readable after the first unlock of the device | The same folder |
| macOS, Windows, Linux | `settings.json` in the data folder. On macOS and Linux, only the user can read this file | The same file |

The data folder on desktop, where `<app>` is the name of the executable of your
app:

| System | Folder |
|---|---|
| macOS | `~/Library/Application Support/<app>/v2ray_box` |
| Windows | `%LOCALAPPDATA%\<app>\v2ray_box` |
| Linux | `$XDG_DATA_HOME/<app>/v2ray_box`, or `~/.local/share/<app>/v2ray_box` |

`DesktopOptions.dataDirectory` selects another folder. On Windows, choose one that
other users cannot read, because the package relies on the folder there.

- The last connection is stored so that a start without your app works: after
  boot, from the tile, with always-on VPN, on demand, or from the Settings app. On
  desktop, `restart` needs it after a new start of the app.
- The settings contain no servers. They do contain `ConfigOptions`, including
  `proxyPassword`.
- On iOS, sing-box keeps its own copy of the configuration in the same folder of
  the App Group.
- On Android, configurations reach the core through memory and are not written
  to a file for it.
- On desktop, the same is true, with one exception: when the core starts through
  the administrator prompt of VPN mode, the configuration is written to a private
  file in the folder `run` of the data folder. The file is deleted as soon as the
  core runs.
- On desktop, the data folder is not excluded from backups.

### Issue #7 in version 1.x

Version 1.x on Android wrote configurations with credentials to the external
storage folder of the app, where other software could read them. Version 2.0
does not use this folder. The first `initialize` deletes the files that 1.x left
there: `active_config.json`, `singbox_config.json` and `ping_*.json`. If your
app was in use on devices that you do not trust, consider new credentials for
the servers.

### Recommendations

- Do not log links, profiles as JSON, or configurations. They contain
  credentials. At the levels `info` and `debug`, the core log can also show visited
  addresses.
- For VPN mode on desktop, set `ipv6Mode` to `Ipv6Mode.preferIpv4`. With the
  default, IPv6 traffic can go around the tunnel and show the real address of the
  user. See the table in [section 15](#configuration-options).
- Set a user name and a password when you use `allowLan`. On desktop in proxy
  mode, this also needs `systemProxy: false`.
- Treat links with `insecure=1` with care. They switch off the check that
  protects against a false server.
- The local ports can be used by every app on the device. If that is a problem,
  set a user name and a password, with the same limit on desktop.

<a id="troubleshooting"></a>
## 21. Troubleshooting

**A link works with sing-box, but Xray reports that it can no longer skip
certificate verification.**
The link has `insecure=1`. Xray removed this feature. Use sing-box, add the
certificate hash (`pcs`) to the link, or remove `insecure` if the certificate is
valid.

**`unsupported` for a server that worked with 1.x.**
Current cores dropped some features. Xray no longer has the HTTP/2 and QUIC
transports and refuses unencrypted VLESS to public addresses. Print
`unsupportedReason` for both cores; see [section 9](#protocol-support).

**`core_missing` on Android, although the files are in the project.**
- `libsingbox.so` must be in `jniLibs/<abi>`, and `useLegacyPackaging` must be
  `true`.
- The device needs a processor type for which a core was built.
- A `libxray.aar` from 1.x has another interface and counts as missing. Build it
  again.
- sing-box in VPN mode also needs `libxray.aar`.

**`core_missing` on iOS.**
The app has no extension for the selected core. Check that the extension is
embedded in Runner and that `V2RAY_BOX_ENGINE` is set on its target.

**`initialize` fails on iOS with a message about the App Group.**
Runner or its provisioning profile does not have the group, or the app does not
know its name. See step 5 and step 6 in [section 5](#ios-setup).

**The connection starts on iOS and fails with a message about the App Group.**
The extension does not have the group. Check the entitlements of the extension
target.

**The iOS app or its extension crashes with `cgo callback before cgo call`.**
Both cores are linked into the same program. Use one extension per core. If you link
`Libbox` into Runner, do not link `LibXray` there.

**The connection fails with a message that the routing options need geo data.**
Call `geoAssets.update()` first; see [section 17](#geo-data).

**sing-box does not start for the first time with `directRegion` or `blockAds`.**
sing-box must download its lists through the first server. If this server cannot
be reached, sing-box stops. Connect with another server once. After that, the
lists are stored.

**The status is `started`, but no page opens.**
Check the server with `pingConnected`. `started` means that the core runs. It
does not mean that the server answers. Then set `logLevel` to `LogLevel.info`
and read the log.

**DNS does not work with my own sing-box JSON on Android.**
See the two notes in [section 10](#raw-json).

**`ping` returns -1 for every Hysteria2, TUIC or WireGuard server on iOS.**
Without the [optional step](#ios-aux-core), only the TCP test is available, and
it cannot test these servers.

**Naive fails on Android.**
The default sing-box build for Android does not contain Naive.

**The app is too large.**
Ship one core only, and build only the processor types that you need. See the
sizes in [section 4](#android-setup) and [section 5](#ios-setup).

**`checkConfigJson` throws an error with the code `busy` on Android.**
A delay test with Xray is running. Try again when it has finished.

**`core_missing` on desktop.**
Run `dart run v2ray_box:setup` for the platform and build the app again. The build
prints a warning when the cores are missing.

**`getCoreInfo` says that a core is not available, although it is in the app.**
The core cannot run on this computer. Check the processor type (`--arch`). On
Linux systems without glibc, such as Alpine, the official sing-box does not run.

**VPN mode throws `unsupported` on macOS.**
The App Sandbox is on. Use proxy mode, or switch the sandbox off; see
[section 6](#macos-setup).

**`connect` throws `unsupported` in proxy mode on desktop.**
The options have a login for the local ports, and `systemProxy` is on. Set
`systemProxy` to `false`, or remove the login.

**The connection fails on desktop with a message that a port is in use.**
Another program uses the port. Select another number, or set `socksPort` and
`httpPort` to 0.

**In VPN mode on desktop, a website shows the real IPv6 address of the user.**
With the default options, IPv6 can go around the tunnel. Set `ipv6Mode` to
`Ipv6Mode.preferIpv4`; see [section 15](#configuration-options).

**Xray does not start in VPN mode on Linux.**
If the message names systemd-resolved, the program `resolvectl` is missing or does
not work. Install systemd-resolved, or use sing-box.

**VPN mode on Linux fails, and no password prompt appears.**
Install the package with `pkexec` (`polkit` or `policykit-1`). The desktop session
also needs a polkit agent that shows the prompt. As an alternative, use `setcap`;
see [section 6](#linux-setup).

**On Linux, programs do not use the proxy.**
The package can set the system proxy for GNOME and KDE only, and some programs do
not follow this setting. Enter the address `127.0.0.1` and the local port in the
settings of the program, or use VPN mode.

**A server with an international domain name does not connect.**
Such names are passed on as written. Use the form that starts with `xn--`.

<a id="migration"></a>
## 22. Migration from 1.x

### Changed behaviour

- Methods no longer return `false` on failure. They return `Future<void>` and
  throw `V2rayBoxException`.
- Settings from 1.x are not read. The app starts with default options once.
- The ports changed: `mixedPort` became `socksPort`, plus `httpPort` for Xray.
- The link parameters `mux` and `mux-max-streams` are ignored. Use
  `ConfigOptions.mux` instead.
- `ConfigOptions` applies from the next connection on, and `restart` takes no
  link.

### Methods

| 1.x | 2.0 |
|---|---|
| `initialize(notificationStopButtonText:, notificationIconName:)` | `initialize(notification: NotificationOptions(...))` |
| `connect(link, notificationTitle:)` | `connect(link)`, and `NotificationOptions.title` |
| `restart(link)` | `restart()`, or `connect(link)` for another server |
| `setCoreEngine('singbox')`, `getCoreEngine()` as text | `setCoreEngine(CoreEngine.singbox)`, `getCoreEngine()` as `CoreEngine` |
| `getCoreInfo()` as a map | `CoreInfo` |
| `watchAlerts()`, `watchLogs()`, `watchPingResults()` with maps | `VpnAlert`, `LogEntry`, `PingResult` |
| `parseSubscription(link)` | `fetchSubscription(url)` or `Subscription.parse(body)` |
| `parseConfig(link)` | `ProxyProfile.parse(link)`; for a check by the core, `buildConfig` and `checkConfigJson` |
| `formatConfig(json)` | `JsonEncoder.withIndent` from `dart:convert` |
| `availablePort()` | Port 0 in `ConfigOptions` |
| `getPlatformVersion`, `proxyDisplayType`, `setLocale`, `generateSubscriptionLink`, `setClashMode` | Removed |

These methods still work, but are deprecated:

| Deprecated | Use |
|---|---|
| `generateConfig(link)` | `buildConfig([ProxyProfile.parse(link)])` |
| `parseConfigLink(link)` | `ProxyProfile.parse(link)` |
| `isValidConfigLink(link)` | `ProxyProfile.tryParse(link) != null` |
| `formatBytes(bytes)` | `VpnStats.formatBytes(bytes)` |
| `setPingTestUrl`, `getPingTestUrl` | `ConfigOptions.connectionTestUrl` |
| `setDebugMode`, `getDebugMode` | `ConfigOptions.logLevel` |
| `setNotificationTitle`, `setNotificationStopButtonText`, `setNotificationIcon` | `setNotificationOptions` |

`parseConfigLink` returns a `ProxyProfile` now and throws `FormatException`.

### Models

| 1.x | 2.0 |
|---|---|
| `VpnConfig`, `VpnConfig.fromLink(link)` | `ProxyProfile`, `ProxyProfile.parse(link)` |
| `VpnConfig.isValidLink(link)` | `ProxyProfile.tryParse(link) != null` |
| `VpnConfig.server` | `ProxyProfile.address` |
| `VpnConfig.protocolDisplayName` | `ProxyProfile.protocol.displayName` |
| `VpnConfig.link` | `ProxyProfile.toLink()` |
| `VpnConfig.id`, `ping`, `isSelected` | Keep these values in your app |

| `ConfigOptions` in 1.x | 2.0 |
|---|---|
| `blockAds`, `bypassLan` | `routing.blockAds`, `routing.bypassLan` |
| `logLevel`, `ipv6Mode` as text | `LogLevel`, `Ipv6Mode` |
| `remoteDnsAddress`, `directDnsAddress` | `dns.remote`, `dns.direct`. The second must be an IP address; `local` is no longer accepted |
| `enableFakeDns` | `dns.fakeDns` |
| `mixedPort` | `socksPort`, and `httpPort` for Xray |
| `mtu`, `strictRoute` | `tun.mtu` (default 1500, was 9000), `tun.strictRoute` |
| `urlTestInterval` in seconds | `connectionTestInterval` as `Duration` |
| `allowConnectionFromLan` | `allowLan` |
| `setSystemProxy` | `systemProxy` |
| `enableTun` | `setServiceMode` |
| `resolveDestination`, `localDnsPort`, `enableClashApi`, `clashApiPort`, `enableDnsRouting` | Removed; the package decides |

### Android project

1. Remove the services `com.example.v2ray_box.bg.VPNService` and
   `com.example.v2ray_box.bg.ProxyService` from your manifest.
2. Remove the permissions that you copied for 1.x, `usesCleartextTraffic`, and
   `QUERY_ALL_PACKAGES` if your app does not need it.
3. Build `libxray.aar` and `libsingbox.so` again with
   `dart run v2ray_box:setup android`. It replaces the scripts that you copied
   from `example/scripts/`, and it builds fixed versions by default.

### iOS project

1. Set the minimum iOS version to 15.0.
2. Remove the old extension target and `PacketTunnelProvider.swift`. They do not
   work with 2.0. Create one extension per core, as in [section 5](#ios-setup).
3. Remove `Libbox` from the pod setup, including the Podfile hook that created
   symbolic links.
4. Replace the key `AppGroupIdentifier` in the extension with `V2rayBoxAppGroup`
   in the `Info.plist` of the app. The keychain group is no longer needed.
5. Build the frameworks again with `dart run v2ray_box:setup ios`. The script
   options `--apple-tool` and `--singbox-apple-dir` no longer exist.

### macOS project

1. Remove the executables that you placed in `macos/Frameworks/`.
2. Run `dart run v2ray_box:setup macos` and commit the changed Xcode project; see
   [section 6](#macos-setup).
3. Remove the Network Extensions entitlement and the packet tunnel target, if you
   added them for 1.x.
4. Select the mode. Version 1.x had only proxy mode on macOS, and proxy mode is
   still the default on desktop. VPN mode is new and asks for an administrator
   password: call `setServiceMode(VpnMode.vpn)` to use it.

Windows and Linux are new in 2.0.
