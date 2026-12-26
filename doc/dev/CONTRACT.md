# v2ray_box 2.0 — architecture and platform contract

This is the normative description of how the Dart layer and each platform fit
together. Code that disagrees with it is wrong, or this file needs a change
that the lead approves first.

Research notes with source citations are in `doc/dev/research/`:
`singbox-1.14.md`, `xray-26.12.md`, `reference-apps.md`. Read the sections you
need before writing config or core-facing code; core behaviour changed a lot
in 2026 and memory of older versions is wrong.

## 1. Decisions

1. **One config generator, in Dart.** Share-link parsing, subscription
   parsing and Xray / sing-box config generation live in `lib/` only. 1.x had
   three native copies (Kotlin, two Swift). Native code never parses a share
   link and never rewrites a config (one exception: section 5.4).
2. **Thin platforms.** A platform runs cores, owns the tunnel, and reports
   status, traffic and logs. Nothing else.
3. **Android and iOS** implement the platform over a method channel.
   **macOS, Windows and Linux** share one pure-Dart implementation that runs
   the official `xray` / `sing-box` executables as child processes
   (`dartPluginClass: V2rayBoxDesktop`); no C++ or Swift is required to run.
4. **Real-delay ping is driven from Dart** through an auxiliary core instance
   (section 4.3), so the logic exists once.
5. **No config on disk in a readable place** (issue #7). Configs travel in
   memory: `runXray` JSON, `sing-box run -c stdin`, `xray run -c stdin:`,
   tunnel start options. Anything that must be persisted goes to app-private
   storage that is excluded from backup.
6. Version **2.0.0**. Breaking changes are allowed where they make the API
   cleaner; every one is listed in `CHANGELOG.md` with its replacement.
7. Android namespace is `io.github.pesaregorg.v2ray_box` (was
   `com.example.v2ray_box`). The plugin's own manifest declares its services
   and permissions, so apps no longer copy them.

Pinned cores: **sing-box v1.14.11**, **Xray-core v26.12.22**,
**libXray v26.12.22**. Build scripts pin these by default and accept an
override.

## 2. Layout and ownership

| Path | Contents | Owner |
|---|---|---|
| `lib/v2ray_box.dart` | public exports | Dart core |
| `lib/src/v2ray_box.dart` | `V2rayBox` facade | Dart core |
| `lib/src/profile/**` | `ProxyProfile`, share-link parse and encode | Dart core |
| `lib/src/config/**` | `ConfigOptions`, Xray and sing-box builders | Dart core |
| `lib/src/subscription/**` | fetch and parse subscriptions | Dart core |
| `lib/src/ping/**` | TCP and real-delay ping | Dart core |
| `lib/src/geo/**` | geo asset download and update | Dart core |
| `lib/src/models/{config_options,vpn_config}.dart` | 1.x models to replace or delete | Dart core |
| `lib/src/platform/v2ray_box_platform.dart`, `method_channel_v2ray_box.dart` | **frozen** platform boundary | lead |
| `lib/src/models/{start_request,platform_setup,core_info,core_engine,vpn_event,vpn_status,vpn_stats,total_traffic,app_info,v2ray_box_exception}.dart` | **frozen** wire models | lead |
| `lib/src/models/android_options.dart`, `android/**`, `example/android/**`, `scripts/android/**` | | Android |
| `lib/src/models/ios_options.dart`, `ios/**`, `example/ios/**`, `scripts/apple/**` | | iOS |
| `lib/src/models/desktop_options.dart`, `lib/src/platform/desktop/**`, `lib/src/setup/**`, `bin/**`, `macos/**`, `windows/**`, `linux/**`, `example/{macos,windows,linux}/**`, `scripts/desktop/**` | | Desktop |
| `example/lib/**`, `example/test/**`, `example/pubspec.yaml` | | Example |
| `README.md`, `CHANGELOG.md`, `doc/guide*.md` | | Docs |
| `test/**` | mirrors `lib/src/**`; each owner tests its own area | by area |

Stay inside your area. If a frozen file is wrong or missing something, tell
the lead what you need and why, and keep working around it; do not edit it.
Platform sessions may add fields to their own `*_options.dart`.

`example/scripts/*.sh` (1.x) move to `scripts/<platform>/`.

## 3. Public Dart API (what the facade must offer)

`V2rayBox()` returns the singleton; `V2rayBox.instance` is the same object.
Action methods throw `V2rayBoxException`; nothing returns a bare `false`
for a failure whose reason is known.

```dart
// lifecycle
Future<void> initialize({NotificationOptions notification, AndroidOptions android,
    IosOptions ios, DesktopOptions desktop, ConfigOptions? options});

// persisted settings (platform read_setting / write_setting)
ConfigOptions get configOptions;       Future<void> setConfigOptions(ConfigOptions o);
Future<CoreEngine> getCoreEngine();    Future<void> setCoreEngine(CoreEngine e);
Future<VpnMode> getServiceMode();      Future<void> setServiceMode(VpnMode m);
Future<PerAppProxyMode> getPerAppProxyMode();   Future<void> setPerAppProxyMode(PerAppProxyMode m);
Future<List<String>> getPerAppProxyList(PerAppProxyMode m);
Future<void> setPerAppProxyList(List<String> packages, PerAppProxyMode m);
Future<void> setNotificationOptions(NotificationOptions o);

// profiles, pure Dart, synchronous
ProxyProfile.parse(String link)            // throws FormatException
ProxyProfile.tryParse(String link)
ProxyProfile.parseAll(String text)         // any subscription body
profile.toLink() / toJson() / fromJson / name / protocol / address / port
profile.supports(CoreEngine)               // e.g. TUIC: sing-box only, XHTTP: Xray only
String buildConfig(List<ProxyProfile> profiles, {CoreEngine? engine, ConfigOptions? options, VpnMode? mode});

// subscriptions
Future<Subscription> fetchSubscription(String url, {String? userAgent, Duration timeout});
// Subscription: profiles, title, updateInterval, userInfo(upload, download, total, expire), supportUrl, webPageUrl

// connection
Future<void> connect(String link, {String name = '', CoreEngine? engine});
Future<void> connectProfile(ProxyProfile profile, {ProxyProfile? detour});
Future<void> connectProfiles(List<ProxyProfile> profiles, {OutboundGroupType group, String name});
Future<void> connectWithJson(String configJson, {String name = '', CoreEngine? engine});
Future<void> disconnect();
Future<void> restart();
Future<bool> checkVpnPermission();     Future<bool> requestVpnPermission();
Future<VpnStatus> getStatus();

// observation
Stream<VpnStatus> watchStatus();   Stream<VpnStats> watchStats();
Stream<VpnAlert> watchAlerts();    Stream<LogEntry> watchLogs();
Future<List<String>> getLogs();    Future<void> clearLogs();
Future<TotalTraffic> getTotalTraffic();   Future<void> resetTotalTraffic();

// ping
Future<int> ping(String link, {int timeout = 7000, PingMode mode = PingMode.real});  // ms, -1 on failure
Future<Map<String, int>> pingAll(List<String> links, {int timeout, PingMode mode, int concurrency});
Stream<PingResult> watchPingResults();
Future<int> pingConnected({int timeout});   // delay through the running connection

// outbound groups (sing-box Clash API, called from Dart)
Future<List<OutboundGroup>> getOutboundGroups();
Future<void> selectOutbound(String group, String tag);
Future<void> urlTestGroup(String group);

// info and tools
Future<CoreInfo> getCoreInfo();
Future<String> checkConfigJson(String configJson, {CoreEngine? engine});   // '' when valid
Future<String> getActiveConfig();
Future<List<AppInfo>> getInstalledApps();   Future<String?> getAppIcon(String packageName);
GeoAssets get geoAssets;                    // status, update(), custom URLs
```

`ConfigOptions` is immutable, has `copyWith`, `toJson` / `fromJson`, and
covers at least: log level; local ports (0 = pick a free one), allow-LAN and
proxy auth; DNS (remote, direct, strategy, fake DNS); routing (bypass LAN,
region-direct presets such as `ir`, `cn`, `ru`, ad blocking, custom rules by
domain / IP / port / protocol / network → proxy, direct or block); IPv6 mode;
TUN (MTU, stack, strict route); sniffing; mux; TLS fragment and noise;
connection-test URL and interval; system proxy on desktop.

1.x names that are trivial to keep stay as `@Deprecated` members that forward
to the new API (`generateConfig`, `parseConfigLink`, `isValidConfigLink`,
`formatBytes`, `setPingTestUrl`, `setDebugMode`, `setNotificationTitle`, ...).
1.x names with no sensible meaning any more are removed and listed in the
changelog (`getPlatformVersion`, `proxyDisplayType`, `setLocale`,
`generateSubscriptionLink`, `setClashMode`).

A profile that the selected core cannot run fails in Dart with
`V2rayBoxException('unsupported', ...)` that names the other core, before
anything reaches the platform.

Added after the platforms were merged (2026-12-26):

- `getActiveConnection()` describes what runs (core, mode, name, profiles,
  group, local ports with the numbers chosen for port 0, start time). It needs
  nothing new from a platform: the start time travels in the `session` JSON
  that a platform already stores and returns from `get_session`.
- `CoreEngine.ofConfig(json)` is the one rule that tells the cores' own
  configurations apart; `connectWithJson` and `checkConfigJson` use it.
- The saved mode defaults to `vpn` on Android and iOS and to `proxy` on macOS,
  Windows and Linux, where VPN mode asks for an administrator's password.

## 4. Platform contract

`V2rayBoxPlatform` (`lib/src/platform/v2ray_box_platform.dart`) is the single
source of signatures. This section adds the wire format for Android and iOS.

Method channel `v2ray_box` and event channels `v2ray_box/status`,
`v2ray_box/stats`, `v2ray_box/alerts`, `v2ray_box/logs`, all with the
standard codec.

### 4.1 Methods

| Method | Arguments | Result |
|---|---|---|
| `setup` | `PlatformSetup.toMap()` | null |
| `start` | `StartRequest.toMap()` | null |
| `stop` | | null |
| `get_status` | | `"stopped" \| "starting" \| "started" \| "stopping"` |
| `get_session` | | String or null |
| `check_vpn_permission`, `request_vpn_permission` | | bool |
| `start_aux` | `{engine, config}` | int handle |
| `stop_aux` | `{handle}` | null |
| `validate_config` | `{engine, config}` | `""` when valid, else the core's error |
| `get_core_info` | | `{xray:{available,version}, singbox:{available,version}, capabilities:[String]}` |
| `get_data_dir` | | String, absolute path |
| `get_total_traffic` | | `{upload:int, download:int}` |
| `reset_total_traffic`, `clear_logs` | | null |
| `get_logs` | | `[String]`, oldest first, at most 500 |
| `get_installed_packages` | | `[{"package-name", "name", "is-system-app"}]` |
| `get_package_icon` | `{packageName}` | base64 PNG or null |
| `read_setting` | `{key}` | String or null |
| `write_setting` | `{key, value}` (null removes) | null |

Failures are `FlutterError` / `PlatformException` with a code from
`V2rayBoxErrorCode` (`unsupported`, `core_missing`, `permission_denied`,
`invalid_config`, `start_failed`, `elevation_denied`, `busy`; the Dart layer
adds `network` for failed downloads) and the real reason as the message.
A method that does not apply to the platform returns the neutral value shown
in the interface docs (empty list, null), not an error.

### 4.2 Start and stop

- `start` returns as soon as the request is accepted. Progress is
  `starting` → `started`, or `starting` → `stopped` plus an alert that says
  why. Never leave the status at `starting`.
- `start` while connected replaces the connection (stop, then start) without
  a visible `stopped` gap where the platform allows it.
- `mode: "vpn"` uses `tun`; `mode: "proxy"` opens only the local inbounds.
- `capabilities` lists what works: `vpn`, `proxy`, `per_app`, `system_proxy`,
  `aux_xray`, `aux_singbox`.
- The platform stores the last `StartRequest` privately so that a restart
  without Flutter (boot, quick-settings tile, always-on, on-demand) can reuse
  it, and returns its `session` from `get_session`.
- Core exit while `started` → status `stopped` and alert `core_crashed`.
- A stored request is replayed as is, possibly on another network and days
  later. So a generated config never contains a value read from the current
  environment (system DNS servers, interface names, the default gateway). If
  a replay fails, the platform reports it with an alert and stays stopped.

### 4.3 Auxiliary core

`start_aux(engine, config)` starts one extra instance that is independent of
the main connection, never touches the tunnel, and opens only the loopback
inbounds named in `config`. It must work both while the main core is running
and while it is stopped. One slot: a second `start_aux` before `stop_aux`
fails with `busy`. The platform kills a leaked instance when the engine
detaches and after 120 s.

The Dart ping engine builds a config with one HTTP-capable inbound per
candidate (`test-in-<i>` → `test-out-<i>`), starts it, waits for the ports,
times an HTTP request through each port, and stops it.

Engine choice per candidate: the selected engine if the platform reports its
`aux_*` capability and the profile supports it; else the other engine under
the same two conditions; else TCP ping (connect time to the server). TCP ping
says nothing for UDP-only protocols (Hysteria, TUIC, WireGuard); those return
-1 when no auxiliary core is available.

### 4.4 Events

| Channel | Payload |
|---|---|
| status | `{"status": String}`; the current value is sent on listen |
| stats | `{"uplink", "downlink"}` bytes per second, `{"uplink-total", "downlink-total"}` bytes since start; optional `connections-in`, `connections-out` |
| alerts | `{"type": String, "message": String?}`, types in `VpnAlertType` |
| logs | `{"message": String}` per line, `{"cleared": true}` after a clear |

Stats rules (issue #4): one sample per second; speed = delta bytes / elapsed
wall time, not delta / nominal interval; never start a poll while the
previous one is in flight; no sample is emitted for a failed poll (do not
emit zeros); polling stops when the status leaves `started` (issue #5.3).

## 5. Config conventions shared by the builders and the platforms

### 5.1 Tags

Outbounds: `proxy` (the one the user's traffic takes; with several profiles
it is the group and members are `proxy-1`...), `direct`, `block`, `dns-out`
(Xray). Inbounds: `tun-in`, `socks-in`, `http-in`, `mixed-in`. Auxiliary
instances use `test-in-<i>` / `test-out-<i>`.

### 5.2 What the builder emits per target

| Platform | Engine | Mode | Inbounds | Notes |
|---|---|---|---|---|
| Android | Xray | vpn | `tun-in` (`protocol: tun`, MTU) + local socks/http | native adds the fd (5.4) |
| Android | Xray | proxy | socks + http | |
| Android | sing-box | vpn | `mixed-in` on loopback | plus `bridgeConfig` (5.3) |
| Android | sing-box | proxy | `mixed-in` | |
| iOS | Xray | vpn | `tun-in` + local socks/http | native finds the utun fd (5.4) |
| iOS | sing-box | vpn | `tun-in` (`type: tun`, addresses, `auto_route`) + `mixed-in` | libbox opens the tunnel |
| desktop | either | proxy | Xray: socks + http; sing-box: `mixed-in` | Dart sets the system proxy |
| desktop | Xray | vpn | `tun-in` with `gateway`, `autoSystemRoutingTable`, DNS options | elevated process |
| desktop | sing-box | vpn | `tun-in` with `auto_route`, `strict_route` | elevated process |

Local inbounds are always present, so `pingConnected` and LAN sharing work in
every mode.

Android specifics for Xray, found on a device:
- The `tun` inbound carries an explicit name, `"settings": {"name": "xray0",
  "mtu": ...}`, in the main config and in `bridgeConfig`. Without it Xray
  enumerates the system's interfaces to pick a name, which Android forbids
  (`netlinkrib: permission denied`).
- The main config carries root `env["libxray.conntrack"] = "true"`, which
  libXray's `resetConnections` needs when the default network changes.

### 5.3 Android sing-box bridge

sing-box on Android is a child process and cannot receive a TUN fd. In VPN
mode the builder also returns `bridgeConfig`: a minimal Xray config with a
`tun` inbound and one `socks` outbound to sing-box's `mixed-in` port (UDP
enabled). The native side runs sing-box first, then Xray with the bridge.
The sing-box config hijacks DNS arriving on `mixed-in`. This path needs
libXray in the app; without it sing-box works in proxy mode only and
`start` fails with `core_missing` that says so.

sing-box's DNS server type `local` does not work in an Android child process
(issue #5.2), and Go's default resolver does not work in-process on Android
either. For Android the builder never relies on the system resolver: direct
lookups go to the configured direct DNS server (an explicit address).

### 5.4 The only config edit a platform may make

Xray on Android and iOS: set root `env["xray.tun.fd"]` to the tunnel fd.
Everything else, including `env["xray.location.asset"]` (the builder sets it
from `getDataDirectory()`), comes from Dart.

### 5.5 Stats endpoints

- Xray: `metrics.listen` on loopback plus `stats` and `policy.system`
  counters; the platform reads `GET /debug/vars` and sums the outbound tags in
  `StatsSpec.outboundTags`.
- sing-box: `experimental.clash_api` on loopback with a random secret; the
  platform reads `/connections` totals with `Authorization: Bearer <secret>`.
  On iOS libbox's command client is used instead.

### 5.6 Files

`get_data_dir` is app-private (`noBackupFilesDir` on Android, the App Group
container on iOS, a per-user app directory on desktop). Geo files
(`geoip.dat`, `geosite.dat`, sing-box rule sets) and core caches live under
it; sing-box's working directory is `<data dir>/singbox`. Default options
must not need any geo file: LAN bypass uses literal CIDR lists.

## 6. Platform architecture

### 6.1 Android (`android/`)

- Xray: libXray AAR in-process, `Invoke` JSON API version 3 (`runXray`,
  `stopXray`, `testXray`, `xrayVersion`), `RegisterDialerController` for
  `VpnService.protect`. The AAR is bound by reflection, so the plugin compiles
  and runs with or without it; its absence at runtime is `core_missing`, not a
  crash.
- sing-box: `libsingbox.so` executable from `nativeLibraryDir`, run with
  `run -c stdin -D <data dir>/singbox`; stdout and stderr feed the log buffer.
  The app's own package is excluded from the VPN, so the child's sockets
  bypass the tunnel.
- libXray refuses `testXray` and a second instance while one is running, so
  the auxiliary Xray instance runs in a separate Android process.
- Issue #7: never use `getExternalFilesDir`; on first `setup` delete the files
  1.x left there (`active_config.json`, `singbox_config.json`, `ping_*.json`).
- Issues #4, #5.1, #5.3: covered by sections 4.4, 5.3 and 4.2.
- New: services and permissions declared in the plugin manifest, boot
  receiver and Quick Settings tile (both opt-in through `AndroidOptions`),
  always-on VPN support, reconnect on network change, speed in notification.
- `QUERY_ALL_PACKAGES` is not declared by the plugin (Play policy review);
  apps that want the full installed-app list declare it themselves. A launcher
  `<queries>` entry makes every app with a launcher icon visible without it.
- As built: one service class (`V2rayBoxService`) covers VPN and proxy-only
  mode. `validate_config` for Xray answers `busy` while an auxiliary Xray
  instance runs. `AndroidOptions.askNotificationPermission` (default true) asks
  for the notification permission on Android 13+ when a connection starts.
  Details and the app setup steps: `doc/dev/handoff-android.md`.

### 6.2 iOS (`ios/`)

- One packet tunnel extension per engine. Linking Libbox and LibXray into one
  binary was tried: it links with duplicate cgo symbols and dies at run time
  (`cgo callback before cgo call`), as libXray's README warns. A dual-core app
  has two extension targets, a single-core app one; the plugin picks the
  provider by engine (`V2rayBoxEngine` in the extension's `Info.plist`, or
  `IosOptions`).
- As built: `start` writes the request to the App Group and the extension
  always reads it from there, so on-demand and Settings-app starts take the
  same path. `IosOptions.onDemand` and `killSwitch` (`includeAllNetworks`).
  With Xray, IPv6 is always routed into the tunnel so that it cannot leak; the
  builder blocks `::/0` when IPv6 is off. With sing-box the `tun` inbound, not
  `TunSpec`, decides addresses and routes; the builder excludes the LAN ranges
  there. Details, app setup steps and the device test plan:
  `doc/dev/handoff-ios.md`. Nothing that needs a real tunnel has run yet.
- sing-box: Libbox 1.14 (`Setup` → `NewCommandServer(handler, platform)` →
  `StartOrReloadService`); the old `NewService` / `BoxService` API is gone.
- Xray: real TUN. Find the utun fd, set `xray.tun.fd`, apply
  `NEPacketTunnelNetworkSettings` from `TunSpec`. Mind the extension memory
  limit.
- The app-side plugin controls `NETunnelProviderManager` and talks to the
  extension with provider messages; it must build and connect without any Go
  framework in the app target.
- Optional, as in 1.x: when `Libbox.xcframework` is linked into the app
  target, the plugin offers `validate_config` and `aux_singbox`. Without it
  both are `unsupported`, and ping degrades as section 4.3 describes. This
  limit is deliberate and documented in the guide.
- Extension source that apps add to their targets ships in the package.
  CocoaPods and Swift Package Manager are both supported.

### 6.3 Desktop (`lib/src/platform/desktop/`)

- One Dart implementation for macOS, Windows and Linux: spawn the core with
  the config on stdin, parse its output into logs, poll stats, keep settings
  in a JSON file under the data directory.
- `LocalProxySpec.setSystemProxy` asks for it; `username` / `password` are
  the credentials of the local ports when the user set any.
- Proxy mode sets and restores the system proxy (macOS `networksetup`, GNOME
  `gsettings` and KDE `kwriteconfig`, Windows registry plus a WinINet refresh
  through `dart:ffi`), and restores it after a crash on the next start.
- VPN mode runs the core elevated with a TUN inbound (issue #6): macOS
  `osascript ... with administrator privileges`, Linux `pkexec`, Windows UAC.
  An elevated child has no pipe from the app and cannot be signalled by it,
  so this path differs from proxy mode: the config is written to a 0600
  `.json` file in the data directory and deleted as soon as the core is up;
  a small elevated wrapper starts the core and ends it when a sentinel file
  disappears or the app's process is gone. The elevation prompt cannot be
  answered by automation, so this path is delivered untested and says so in
  the guide.
- The 1.x native `macos/`, `windows/` and `linux/` plugin sources are
  deleted, apart from whatever minimal build glue bundling the executables
  turns out to need.
- `dart run v2ray_box:setup <platform>` puts pinned, checksum-verified
  official binaries (and `wintun.dll` on Windows) where the app bundles them.
- As built: there are no `macos/`, `windows/` or `linux/` directories in the
  package; `setup` patches the app's runner project once so that the build
  bundles and signs the executables. A core never outlives the app and system
  settings come back, also after a kill (a helper process on a pipe, plus a
  restore record for power cuts). On macOS the elevated script also sets the
  system DNS for both cores. A system proxy together with a login on the local
  ports is refused (`unsupported`). On Linux the Xray builder routes two
  halves instead of `0.0.0.0/0`. Verified: macOS proxy mode end to end, Linux
  proxy and VPN mode in a container; never run: macOS and Windows VPN mode with
  a real prompt, all of Windows. Details: `doc/dev/handoff-desktop.md`.

## 7. Local development

- Built core artifacts are kept in `.cores/<platform>/` of the main checkout
  (ignored by git, never committed) so that sessions reuse them. Your brief
  gives the absolute path. `.cores/darwin-arm64/` has `xray` and `sing-box`
  built from the pinned tags (that sing-box build has no `naive`).
- Use them to validate generated configs (`sing-box check`,
  `xray run -test`) and as local servers for end-to-end tests.
- A config that only passes a JSON-shape unit test is not verified. Where a
  core can be run, run it and send traffic through it.
