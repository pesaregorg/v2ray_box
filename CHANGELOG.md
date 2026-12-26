## 2.0.0

A rewrite of the package. Not every platform has run on real hardware yet; see
the [platform status](https://github.com/pesaregorg/v2ray_box/blob/main/doc/guide.md#platform-status).
The [migration section](https://github.com/pesaregorg/v2ray_box/blob/main/doc/guide.md#migration) of the guide has every change with its replacement.

**Breaking changes: Dart API**

* Requires Flutter 3.38.0 and Dart 3.10.4.
* Methods return `Future<void>` and throw `V2rayBoxException` instead of returning `false`. Catch the exception and read `code`.
* `VpnConfig` is replaced by `ProxyProfile`. Use `ProxyProfile.parse(link)` or `tryParse(link)`. Keep `id`, `ping` and `isSelected` in your app.
* `initialize` takes `NotificationOptions`, `AndroidOptions`, `IosOptions`, `DesktopOptions` and `ConfigOptions` instead of single notification texts.
* `connect` no longer has `notificationTitle`. Use `NotificationOptions.title`.
* `restart` takes no link. Use `connect(link)` for another server.
* `setCoreEngine` and `getCoreEngine` use `CoreEngine` instead of text.
* `getCoreInfo`, `watchAlerts`, `watchLogs` and `watchPingResults` return `CoreInfo`, `VpnAlert`, `LogEntry` and `PingResult` instead of maps.
* `ConfigOptions` has a new shape with `dns`, `routing`, `tun`, `mux` and `fragment`. Settings saved by 1.x are not read.
* The link parameters `mux` and `mux-max-streams` are ignored. Use `ConfigOptions.mux`.
* `mixedPort` is replaced by `socksPort`, plus `httpPort` for Xray.
* `parseSubscription` is replaced by `fetchSubscription(url)` and `Subscription.parse(body)`.
* `parseConfig` is removed. Use `ProxyProfile.parse(link)`, or `buildConfig` with `checkConfigJson`.
* `formatConfig` is removed. Use `JsonEncoder.withIndent`.
* `availablePort` is removed. Use port 0 in `ConfigOptions`.
* `getPlatformVersion`, `proxyDisplayType`, `setLocale`, `generateSubscriptionLink` and `setClashMode` are removed without replacement.
* Deprecated, still working: `generateConfig`, `parseConfigLink`, `isValidConfigLink`, `formatBytes`, `setPingTestUrl`, `getPingTestUrl`, `setDebugMode`, `getDebugMode`, `setNotificationTitle`, `setNotificationStopButtonText`, `setNotificationIcon`.

**Breaking changes: Android**

* The native package is `io.github.pesaregorg.v2ray_box`. Remove the `com.example.v2ray_box` services and the copied permissions from your manifest; the plugin declares its own.
* `libxray.aar` from 1.x no longer works. Build it again.
* `dart run v2ray_box:setup android` builds the cores at pinned versions. It replaces the scripts in `example/scripts/`.
* The plugin does not need `QUERY_ALL_PACKAGES` or `usesCleartextTraffic`. Remove them unless your app needs them.

**Breaking changes: iOS**

* The minimum version is iOS 15.0.
* Each core has its own packet tunnel extension. Replace the 1.x extension and its `PacketTunnelProvider.swift`.
* The app names its App Group with `V2rayBoxAppGroup` in `Info.plist` or with `IosOptions.appGroup`. Remove `AppGroupIdentifier` from the extension.
* `dart run v2ray_box:setup ios` builds the cores and copies the extension sources. It replaces the scripts of 1.x.

**Breaking changes: macOS**

* `dart run v2ray_box:setup macos` adds the official core executables to the app. Remove the executables that you placed in `macos/Frameworks/`.
* The default mode on macOS stays proxy mode, as in 1.x. VPN mode is new: call `setServiceMode(VpnMode.vpn)`.
* No Network Extensions entitlement and no packet tunnel target is needed.

**New: servers and configuration**

* Configurations are created in Dart, once for all platforms.
* New protocols: AnyTLS, Naive, Snell, MASQUE, ShadowTLS, SOCKS and HTTP proxy.
* New transport and security features: VLESS encryption, REALITY with ML-DSA-65, Encrypted Client Hello, certificate pinning, Hysteria2 port hopping and Gecko obfuscation.
* `ProxyProfile.supports` and `unsupportedReason` say which core can run a server.
* Import of sing-box and Xray JSON.
* `fetchSubscription` with title, update interval, traffic and expiry.
* `buildConfig` shows the configuration of a connection without starting it.

**New: connections**

* `connectProfiles` for several servers: `urlTest`, `selector` (sing-box) and `loadBalance` (Xray).
* `getOutboundGroups`, `selectOutbound` and `urlTestGroup` for running sing-box groups.
* Chains of servers with `detour`.
* Connecting during a connection replaces it.
* A running connection is found again after an app restart. `getActiveConnection` returns its core, mode, servers, local ports and start time.
* `CoreEngine.ofConfig` tells which core a complete configuration is written for.

**New: options**

* Routing rules, and presets for a region, advertising, QUIC and the local network.
* TLS fragment and noise, mux, and sniffing.
* Login for the local ports, and sharing them in the local network.
* `geoAssets` downloads and updates the geo data of Xray.

**New: delay tests**

* `PingMode.real` and `PingMode.tcp`, `pingProfiles`, `pingConnected` and a `concurrency` parameter.

**New: platforms**

* Android: start after boot, Quick Settings tile, always-on VPN, reconnect after a network change, and speed in the notification.
* iOS: proxy mode, `onDemand` and `killSwitch`. The tunnel has not yet run on a device.
* Windows and Linux are new, and macOS is rewritten: one implementation in Dart runs the official core executables, in proxy mode with the system proxy and in VPN mode.
* Desktop: a core never outlives the app, and changed system settings are restored, also after the app was killed.
* Desktop status: on macOS, only proxy mode has run. On Linux, both modes ran in a container. Nothing has run on Windows yet.
* `dart run v2ray_box:setup <platform>` adds the cores to an app on every platform.

**Fixes**

* Traffic speed no longer flickers: one reading per second, no overlapping readings, no false zeros ([#4](https://github.com/pesaregorg/v2ray_box/issues/4)).
* Android: `connectWithJson` works with sing-box in VPN mode ([#5](https://github.com/pesaregorg/v2ray_box/issues/5)).
* Android: created configurations no longer use the system resolver, which does not work in the sing-box child process ([#5](https://github.com/pesaregorg/v2ray_box/issues/5)).
* Traffic readings stop when the connection ends ([#5](https://github.com/pesaregorg/v2ray_box/issues/5)).
* macOS: VPN mode with a TUN device, for which the core is started with administrator rights. It has not yet run on macOS, because the test needs an administrator password; the same VPN mode carried traffic on Linux ([#6](https://github.com/pesaregorg/v2ray_box/issues/6)).
* Android: configurations are no longer written to external app storage. The first `initialize` deletes the files that 1.x left there ([#7](https://github.com/pesaregorg/v2ray_box/issues/7)).

**Cores**

* Xray-core v26.12.22 (libXray v26.12.22)
* sing-box v1.14.11

## 1.0.6 - 2026-02-25

* Android: migrated Xray Android core flow from 2dust `libv2ray.aar` path to `XTLS/libXray` (`libxray.aar`) build pipeline.
* Android: added script-based core build workflow for app integrators (`build_android_libxray.sh`, `build_android_libsingbox.sh`).
* Docs: removed manual core copy instructions from the main README and replaced them with script-first setup instructions.
* Example tests: fixed `example/test` failure by updating `widget_test.dart` to current app shell behavior.
* Example integration tests: stabilized `core_engine_smoke_test.dart` by making live VPN smoke optional via `--dart-define=RUN_LIVE_CORE_SMOKE=true`.
* Android/core integration: additional fixes and refinements across runtime behavior, compatibility parsing, and setup docs.

## 1.0.5 - 2026-02-24

* Android: aligned service start/stop lifecycle with v2rayNG behavior to reduce first-connect no-traffic states.
* Android: improved disconnect responsiveness by closing TUN immediately on stop/error/destroy paths.
* Android: improved core shutdown handling (`shutdown` callback + `Core stopped` status) to avoid stale connected state.
* Android: improved ping cancellation/timeout reliability for single and batch tests with safer executor lifecycle handling.
* Android: added VPN underlying-network callback handling for more stable traffic routing.
* Example (Android): improved group ping UI update consistency when duplicated links exist.
* Docs: fixed broken Android `libv2ray.aar` tutorial link to `https://github.com/2dust/AndroidLibXrayLite/releases` (Fix Link #1).

## 1.0.4 - 2026-02-23

* Android: fixed stale ping loading state after app background/close; ping sessions are now canceled reliably and transient loading states are not persisted.
* Android: improved core switch/start lifecycle (xray/sing-box) to force clean stop before restart and avoid broken first-connect states.
* Android: improved xray disconnect responsiveness by closing TUN immediately and bounding core shutdown wait.
* Android: hardened sing-box process restart/stop flow to avoid stale process issues after repeated engine switches.
* Example (Android): added Proxy mode endpoint helper card with core-specific local addresses, copy action, and local listener test button.
* Example (Android): fixed Proxy helper layout overflow on small screens.

## 1.0.3 - 2026-02-22

* Android: improved sing-box config generation (DNS/route defaults, transport normalization, domain resolver handling) for better compatibility with V2Ray links.
* Android: fixed sing-box "connected but no traffic" scenarios by using stable direct DNS fallback and waiting for sing-box inbound readiness before starting the VPN bridge.
* Android: optimized ping implementation with bounded parallelism and timeout controls; added default timeout `7000ms` for `ping` and `pingAll` (optional override).
* Android: improved Xray outbound normalization and transport/TLS parsing consistency for legacy/partial links.
* Docs/example: updated ping timeout usage and default ping URL to `https://www.gstatic.com/generate_204`.

## 1.0.2 - 2026-02-22

* Docs: added required Android manifest permissions/services used by the example app.
* Docs: unified Android Gradle settings into a single section to avoid duplicated setup steps.

## 1.0.1 - 2026-02-22

* Android: improved Xray/Sing-box config normalization for V2Ray links with empty or legacy query fields.
* Android: fixed VLESS/VMess/Trojan handling for `tcp + headerType=http`, TLS/Reality defaults, and SNI fallback behavior.
* Android: improved gRPC and insecure flag parsing compatibility (`allowInsecure` / `insecure`).
* Android: reduced VPN TUN MTU from `9000` to `1500` for better mobile network stability.

## 1.0.0

* **Dual-core support** — Xray-core and sing-box with runtime switching via `setCoreEngine()` / `getCoreEngine()`
* **Protocols** — VLESS, VMess, Trojan, Shadowsocks, Hysteria, Hysteria2, TUIC, WireGuard, SSH
* **Transports** — WebSocket, gRPC, HTTP/H2, HTTPUpgrade, xHTTP, QUIC
* **Security** — TLS, Reality, uTLS fingerprint, Multiplex (mux)
* **VPN & Proxy modes** — Full-device VPN via TUN or local SOCKS/HTTP proxy
* **Real-time traffic stats** — Xray stats API and sing-box Clash API
* **Ping testing** — Single and parallel batch ping with streaming results
* **Per-app proxy** — Include/exclude specific apps from VPN (Android)
* **Persistent traffic storage** — Cumulative upload/download across sessions
* **Customizable notifications** — Title, icon, stop button text (Android)
* **Config utilities** — Parse, validate, generate, format configs
* **Subscription support** — Parse and generate subscription import links
* **Debug mode** — Toggle verbose logging
* **Platform support** — Android, iOS (VPN via NetworkExtension), macOS (system proxy)
* **iOS** — sing-box via HiddifyCore xcframework, Xray via XrayConfigBuilder with PacketTunnel extension
* **macOS** — Both cores run as CLI binaries (subprocesses) with automatic system proxy configuration
