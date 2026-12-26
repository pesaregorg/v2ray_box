# Reference apps survey (2026-12-26)

Shallow clones of the default branches:

| Repo | Commit |
|---|---|
| hiddify/hiddify-app | `4e1d36f` (2026-12-26) |
| hiddify/hiddify-core | `0a0d403` (2026-12-25) |
| 2dust/v2rayNG | `49a17b3` (2026-12-25) |
| XIIIFOX/flutter_vless | `ace2452` (2026-12-20) |
| SagerNet/sing-box (`src/sing-box`, cloned by another task; used only for system-proxy commands) | `dd41fd8` (2026-12-23) |

Caveats: nothing was built or run. The app pins `core.version=6.2.1` (`dependencies.properties`), while core facts come from hiddify-core's default branch. Submodules `hiddify-sing-box` and `ray2sing` were not cloned. "Not verified" means not seen in the code read.

Path shorthand: `HA/` = hiddify-app, `HC/` = hiddify-core, `NG/` = `v2rayNG/V2rayNG/app/src/main/java/com/v2ray/ang/`, `FV/` = flutter_vless.

---

## Part 1. Platform integration

### 1.1 hiddify-app

One Go core (hiddify-core, a sing-box fork) for every platform. Dart talks to it over **gRPC**.

**Build / fetch.** `HA/Makefile:514-562` downloads release tarballs `hiddify-core-<platform>.tar.gz` from GitHub releases:
- Android → `android/app/libs/` (`:514`)
- Windows, Linux, macOS → `hiddify-core/bin/` (`:521-549`)
- iOS → `ios/Frameworks/` (`:559`)

The core is built with "sing-ffi", not gomobile: `HC/platform/ffi/ffi.json` emits `hiddify-core.aar` (java package `com.hiddify.core`), `HiddifyCore` (iOS 15) and `HiddifyTunnelCore` (macOS 13). Desktop libraries are cgo `-buildmode=c-shared` (`HC/Makefile:119-127, 340-353`).

**Android**
- Shipping: AAR picked up by `implementation fileTree(dir: 'libs')` (`HA/android/app/build.gradle:203`). The build rejects an old gomobile `libbox` AAR (`:170-197`). ABIs x86_64, armeabi-v7a, arm64-v8a (`:130`); `useLegacyPackaging = true` (`:146`).
- TUN: `VpnService.Builder` in `HA/android/app/src/main/kotlin/com/hiddify/hiddify/bg/VPNService.kt:140-216` (addresses, routes, `establish()`), `protect(fd)` at `:67`, `onRevoke` at `:58`.
- Service: `BoxService.kt` (foreground `specialUse`), manifest `BIND_VPN_SERVICE` and `SUPPORTS_ALWAYS_ON` (`AndroidManifest.xml:242-259`). Also `BootReceiver.kt`, `TileService.kt`, `KillSwitch.kt`, `DefaultNetworkMonitor.kt`.
- Core setup: `utils/CoreSetup.kt` (`SetupOptions`: paths, gRPC listen address, mode, memory limit).
- IPC: MethodChannel `com.hiddify.app/method` (`MethodHandler.kt:30`), EventChannels `service.status`, `service.alerts` (`EventHandler.kt:15-16`), `service.logs` (`LogHandler.kt:12`). The start event carries the gRPC port (`lib/hiddifycore/core_interface/core_interface_mobile.dart:266-321`); two gRPC channels, foreground and background (`:205-210`).

**iOS**
- Shipping: local Swift package `ios/Frameworks/HiddifyCore` referenced by `ios/Runner.xcodeproj/project.pbxproj:1598-1600`, linked into the app and the extension targets.
- TUN: `ios/HiddifyPacketTunnel/PacketTunnelProvider.swift` with `SingBox/ExtensionProvider.swift` and `ExtensionPlatformInterface.swift`. Managed with `NETunnelProviderManager` (`ios/Runner/VPN/VPNManager.swift:120-316`); `includeAllNetworks` is the kill switch (`:155-186`), `isOnDemandEnabled` (`:198`).
- Entitlements (`ios/HiddifyPacketTunnel/HiddifyPacketTunnel.entitlements`): `networkextension = packet-tunnel-provider`, app group, `vpn.api = allow-vpn`.
- IPC: handlers in `ios/Runner/Handlers/` (method + status/alerts event channels), `sendProviderMessage("stats")` (`VPNManager.swift:265`). `ios/HiddifyPacketTunnel/TrafficReader.swift:28-60` reads a Clash-API websocket `ws://127.0.0.1:10864/traffic` (whether it is still in use: not verified).

**macOS**
- Shipping: app core `hiddify-core.dylib` in `Contents/Frameworks` (`core_interface_desktop.dart:58`), run by a helper app `Contents/Helpers/Hiddify Core.app` (`macos/scripts/embed-core-helper.sh:7-100`; `core_process.dart:91-92`). Tunnel core is the local Swift package `macos/Frameworks/HiddifyTunnelCore` (`project.pbxproj:1686-1688`).
- TUN, variants (`macos/Runner/Configs/*.xcconfig`):
  - `AppStore.xcconfig`: NE app extension `HiddifyPacketTunnelAppex`, entitlement `packet-tunnel-provider`.
  - `NetworkExtension.xcconfig`: system extension `HiddifyPacketTunnel`, `packet-tunnel-provider-systemextension`, plus `system-extension.install` (`Release.entitlements`; `SystemExtensionController.swift:287-351`, on-demand rule at `:339`).
  - Other builds (no NE entitlement): a root **launchd** "tunnel service", installed by `macos/AdminBgService/install-admin-bgservice.sh` (LaunchDaemon, app copied to `/Library/Application Support/Hiddify/AdminBgService/`); it stops when the app exits (`core_interface_macos.dart:96`).
- Service elevation: `macos/Runner/AdminBgServiceController.swift:316-336` runs `install-admin-bgservice.sh` via `NSAppleScript` `do shell script ... with administrator privileges` (asked once). Teardown: `admin_bgservice disconnect` (desktop CLI, `core_interface_desktop_tun.dart:458`); `macos/AdminBgService/uninstall-admin-bgservice.sh`.
- Elevation fallback: `osascript -e 'do shell script ... with administrator privileges'` to release the kill switch (`core_interface_macos.dart:550-559`).

**Windows**
- Shipping (`windows/CMakeLists.txt:91-110`): `hiddify-core.dll`, `libcronet.dll`, and launcher exes `HiddifyCore.exe`, `HiddifyCli.exe`, `HiddifyAdmin.exe`, `HiddifyCoreEngine.exe` (C launcher `HC/cmd/launcher/main.c` linked to the DLL, `HC/Makefile:233-240`).
- Loading: the UI's core runs as a **child process** (`libraryForFrontend => false`, `core_interface_desktop.dart:168-184`; `core_process.dart:85-130` passes `--base-dir --listen --mode --owner-pid`). The child stops and restores the system proxy when stdin closes (`core_process.dart:33, 250`). Restart after crash and port fallback: `core_interface_desktop.dart:353-445`. mTLS identity: `grpc_client_identity.dart`, `mtls_channel_cred.dart`.
- TUN: a Windows service ("admin_bgservice", `kardianos/service`, restart on failure; `HC/v2/hcore/adminbgservice/platform_service.go:186-220`), installed through UAC with `ShellExecuteExW` verb `runas` (`HC/v2/hcore/admin_bgservice_elevate_windows.go:18-102`). Dart reaches it on port 18020 with header `x-hiddify-secret` (`core_interface_desktop_tun.dart:33-40, 339`).
- wintun: app CMake installs no `wintun.dll`; presumably inside the core's TUN stack (not verified).
- Kill switch: WFP (`HC/v2/killswitch/wfp_windows.go`).

**Linux**
- Shipping (`linux/CMakeLists.txt:115-119`): `lib/hiddify-core.so` and `HiddifyCli`. Same child-process model.
- TUN: the same background service as root (systemd unit, `HC/v2/hcore/adminbgservice/systemd_unit.go`). Elevation in `HC/v2/hcore/admin_bgservice_elevate_linux.go:39-139`: passwordless `sudo -n`, else `pkexec`, else `sudo -A` with an askpass dialog.
- AppImage: Dart itself starts the service with `pkexec`/`sudo` and sends the secret on stdin (`core_interface/appimage_service.dart:50-190`). Dart also runs `pkexec ... admin_bgservice killswitch release` (`core_interface_desktop_tun.dart:740-756`). So the "Flutter never elevates" comment (`:28`) is not fully true.
- Kill switch: nftables (`HC/v2/killswitch/nft_linux.go`); macOS uses pf (`pf_darwin.go`).

**System proxy.** The core does it through sing-box `set_system_proxy` on the mixed inbound (`HC/v2/config/system_proxy.go`). A root core cannot touch the user's session, so on Windows/Linux it returns the target and the app asks the user-level core via RPC `SetSystemProxyEnabled` (`HC/v2/hcore/system_proxy.go:15-70`).
The OS commands live in the fork (not cloned). Upstream SagerNet sing-box `common/settings/` (assumed similar, not verified for the fork):
- Windows: `sing/common/wininet` `SetSystemProxy` / `ClearSystemProxy` (`proxy_windows.go:31,44`; implementation not inspected).
- Linux: `gsettings set org.gnome.system.proxy[.http|.https|.socks] ...`, `mode manual|none`; KDE `kwriteconfig5/6` + `dbus-send` KIO reparse; refuses as root without the user (`proxy_linux.go:38-152`).
- macOS: `networksetup -setwebproxy | -setsecurewebproxy | -setsocksfirewallproxy` and `...state off`, device from `-listallhardwareports` (`proxy_darwin.go:82-163`).

**Status, stats, logs.** gRPC service `HC/v2/hcore/hcore_service.proto`: streams `CoreInfoListener` (status), `GetSystemInfoStream` (traffic/memory), `OutboundsInfo` / `MainOutboundsInfo` (groups, delays), `LogListener`; calls `Start`, `Stop`, `Restart`, `HotReload`, `SelectOutbound`, `UrlTest`, `DownloadTest`/`UploadTest`, `Parse`, `GenerateWarpConfig`. Dart side: `lib/hiddifycore/hiddify_core_service.dart:749-800, 1184`.

### 1.2 flutter_vless

Core is **Xray** only. Federated plugin.

**pubspec** (`FV/pubspec.yaml:64-73`, `FV/packages/*/pubspec.yaml`):
- `android: default_package: flutter_vless_android`
- `ios: pluginClass: FlutterVlessPlugin`
- `macos: default_package: flutter_vless_macos`
- `windows: default_package: flutter_vless_windows`
- Each implementation package: `pluginClass: FlutterVlessPlugin`.
- No `dartPluginClass` and no `ffiPlugin` anywhere. `registerWith()` exists in the three implementation libs and `lib/flutter_vless_ios.dart`, but no pubspec references it.
- No Linux.

Depends on `archive`, `crypto`, `path`, `xml`, `yaml`. Ships executables `setup`, `doctor`, `setup_macos_vpn`, `setup_apple_controls` (`bin/`).

**Android**
- Shipping: Maven AAR `dev.tfox.fluttervless:xray-android:26.11.9-protect1` (`packages/flutter_vless_android/android/build.gradle:158-162`), source in `FV/android_runtime/xray_android`. It contains `libxray.so` and `libtun2socks.so`, which are **executables** run with `ProcessBuilder` from `nativeLibraryDir` (`xray/core/XrayCoreManager.kt:394-502`, `xray/service/XrayVPNService.kt:573`). No gomobile/JNI.
- TUN: `VpnService.Builder` (`XrayVPNService.kt:543-550`), fd handed to tun2socks (`xray/service/FileDescriptorTransfer.kt`), socket protection over a local socket (`XraySocketProtector.kt`, env `FLUTTER_VLESS_PROTECT_SOCKET`). Network callback `:139`, always-on detection `:152`.
- Manifest: VpnService and tile service in process `:RunSoLibXrayDaemon`, `specialUse` (`src/main/AndroidManifest.xml:15-39`). Quick tile: `VlessTileService.kt`, `NativeQuickAccess.kt`.
- IPC: MethodChannel `flutter_vless`, EventChannel `flutter_vless/status` (`FlutterVlessPlugin.kt:74-79`).
- Stats: `libxray.so api statsquery --server=127.0.0.1:<port> --pattern inbound>>>tag>>>traffic>>>`, then broadcast to the plugin (`XrayCoreManager.kt:557-624`).

**iOS**
- Shipping: `XRay.xcframework` (gomobile headers), downloaded with checksum by `ios/flutter_vless.podspec` `prepare_command` or as SwiftPM binary target (`ios/flutter_vless/Package.swift:11-23`). HEV tun2socks from SwiftPM `Tun2SocksKit 5.15.0` (`:38`).
- TUN: packet tunnel provider `ios/flutter_vless/Sources/flutter_vless_tunnel_support/FlutterVlessPacketTunnelProvider.swift` (`startXRay` in-process, HEV for packets, `setTunnelNetworkSettings` `:1045`). The host app needs an `XrayTunnel.appex` target, entitlement `packet-tunnel-provider` and an app group, scaffolded by `lib/src/setup/apple_project.dart`; `initializeVless` takes `providerBundleIdentifier` (suffix `.XrayTunnel`) and `groupIdentifier` (`Sources/flutter_vless/FlutterVlessPlugin.swift:1035-1057`).
- IPC: method + event channel (`Sources/flutter_vless/FlutterVlessPlugin.swift:416-419`); traffic and logs by `sendProviderMessage("xray_traffic")` (`:503`, `:800`).

**macOS**
- Shipping: `XRay.xcframework` downloaded by the podspec with SHA-256 (`packages/flutter_vless_macos/macos/flutter_vless_macos.podspec:21-51`) or SwiftPM; `HevSocks5Tunnel` via Tun2SocksKit (`Package.swift:31-48`). Core is in-process.
- TUN: NE packet tunnel app extension, `NETunnelProviderManager` (`FlutterVlessPlugin.swift:1742, 1878`), provider in `Sources/flutter_vless_macos_tunnel_support/`. No root helper seen.
- System proxy (proxy mode): `SCPreferences` with `SCPreferencesCreateWithAuthorization`, commit/apply, saved values restored (`FlutterVlessPlugin.swift:242-344`). Not `networksetup`.
- Stats: Xray `inbound>>>tag>>>traffic` counters (`:696-705`); HEV byte counters through the provider in VPN mode (`:862`).

**Windows**
- Shipping: the plugin DLL bundles nothing (`windows/CMakeLists.txt:70-80`). the `setup` executable (`lib/src/setup/windows.dart`) downloads pinned, SHA-checked `xray.exe`, `tun2socks.exe`, `wintun.dll` and adds a CMake include to the host app (`lib/src/setup/windows.dart:18-125`; `windows/XRAY_SETUP.md:5-29`).
- Loading: **child processes** via `CreateProcessW` inside a job object with `KILL_ON_JOB_CLOSE` (`native_runtime.cpp:133-148`), binary found by `FindBundledFile` (`:218`).
- TUN: wintun + tun2socks; the app must already run as administrator (`vpn_service.cpp:259-260`); no `runas` or service seen. Addresses/DNS via `netsh.exe` (`:229-231, 693`), routes via `CreateIpForwardEntry2` (`:725-738`). WFP protection: `traffic_protection.cpp`.
- System proxy: `InternetSetOptionW(INTERNET_OPTION_PER_CONNECTION_OPTION)` then `SETTINGS_CHANGED` and `REFRESH` (`proxy_service.cpp:361-384`), not raw registry writes.
- IPC: C++ MethodChannel + EventChannel (`flutter_vless_plugin.cpp:283-357`); method names at `:442-737`.

**Linux**: not supported.

**Public Dart API** (`FV/lib/flutter_vless.dart`)
- `FlutterVless({required onStatusChanged, VlessOptions options})`. Status is a constructor callback, not a public stream.
- Instance: `requestPermission`, `initializeVless`, `startVless`, `startVlessWithReport`, `stopVless`, `getServerDelay`, `getConnectedServerDelay`, `getCoreVersion`, `getProviderDebugSnapshot`, `getBalancerSelections`, `getCapabilities`, `getCoreCapabilities`, `validateProfile`, `validateProfileJson`, `requestAddQuickTile`, `clearQuickAccessProfile`.
- Static: `parse`, `parseMany`, `parseFromURL`, `fetchSubscription`, `refreshSubscription`.
- Exports: platform interface (`VlessPlatform` with the same methods, `VlessStatus{duration, uploadSpeed, downloadSpeed, upload, download, state, connectionState}`, `VlessOptions`), `FlutterVlessURL` (`getFullConfiguration`, `buildProxyOutbound`), `VlessSubscriptionParser`, `XraySubscriptionRefresh`.
- `XrayProfile.build/edit/toCoreJson` with draft methods `addNode`, `addGroup`, `setHealthProbe`, `addRule`, `setRoutingDomainStrategy`, `addDnsServer`, `setDnsOptions`, `setFreedomFinalRules`, `setGeoDataSchedule`, `setDefaultRoute`, `setRaw`, `removeRaw`, `requireCoreAtLeast` (`lib/xray_profile.dart:41-381`).

---

## Part 2. Feature inventory

Core keys are given for sing-box (SB) and Xray (XR). "Source" shows where it was seen; key names for the core not used by that source are general knowledge and marked (verify).

| Capability | What it does → core mapping | Source |
|---|---|---|
| Routing presets | bypass LAN, region direct, global → SB `route.rules` + `rule_set` / XR `routing.rules` with `geoip:/geosite:` | `HC/v2/config/builder.go:856-1190` (`BypassLAN`, `Region` → domain suffix `.<region>`, `geosite-<region>`, `geoip-<region>`); NG `custom_routing_{white,black,global,white_iran,white_russia}` assets, `pref_vpn_bypass_lan`, `pref_routing_domain_strategy` |
| Custom rules | domain/IP/port/protocol/network → proxy, direct, block | `HA/lib/singbox/model/singbox_rule.dart`, `features/route_rules/`; NG `pref_routing_ruleset` |
| Block ads/malware | remote rule sets → SB `action: reject` (verify) | `builder.go:1036-1105` (`hiddify-geo` `.srs` URLs) |
| DNS: remote / direct / DoH | separate resolvers → `dns.servers` + `dns.rules` | HA `remoteDnsAddress`, `directDnsAddress`, `*DomainStrategy`, `remoteDnsOnly` (`features/settings/data/config_option_repository.dart`); NG `pref_remote_dns`, `pref_domestic_dns`, `pref_dns_hosts`, `parallel_query`, `serve_stale`, `pref_vpn_dns` |
| Fake DNS / local DNS | synthetic IPs → SB `fakeip` server, XR `fakedns` | HA `enableFakeDns` (`builder.go:476-479`); NG `pref_fake_dns_enabled`, `pref_local_dns_enabled`, `_port` (`NG/core/CoreConfigManager.kt:592-641`) |
| Sniffing / route-only | recover domain → SB rule `action: sniff`, XR `sniffing{enabled,destOverride,routeOnly}` | `builder.go:902`; `CoreConfigManager.kt:553-584` |
| Mux | multiplexing → SB `multiplex{protocol,max_streams,padding}`, XR, as v2rayNG now emits it, outbound `settings.multiplex{maxInnerConns,xudpMaxInnerConns,xudpProxyUDP443: reject/allow/skip,maxReuseTimes,xudpMaxReuseTimes}` (`NG/dto/V2rayConfig.kt:103,128-133`; with a VLESS flow only the XUDP keys are set) | HA `enableMux`, `muxProtocol`, `muxPadding`, `muxMaxStreams` (`HC/v2/config/outbound.go:14-16`); NG per profile (`CoreOutboundBuilder.kt:55-90`) |
| TLS fragment | split ClientHello → SB `tls_fragment{size,sleep}` dialer option, XR `streamSettings.finalmask` type `fragment` | `builder.go:413-424`; NG `pref_fragment_{enabled,packets,length,interval,maxsplit}`, `CoreOutboundBuilder.kt:503-565, ~801` |
| Noise / anti-DPI extras | UDP noise, mixed-case SNI, TLS SNI spoof, record padding | HA `unblockerWarpNoise*`, `enableTlsMixedSniCase`, `tlsSpoofSni/Method/Ttl`, `enableTlsPadding` (padding disabled in `outbound.go:91`); NG `finalMask` profile field (XR `freedom.noises` / finalmask noise, verify) |
| Allow LAN / proxy sharing | listen `0.0.0.0`, with auth → inbound `listen`, `users` | HA `allowConnectionFromLan`, `lanSharingPassword/AllowedIps/TrustedWifi/Port` (`HC/v2/config/lan_sharing_guard.go`); NG `pref_proxy_sharing_enabled` (`CoreConfigManager.kt:536`) |
| Local ports and auth | mixed/socks/tproxy/redirect/direct inbounds; random port and credentials | HA `mixedPort`, `tproxyPort`, `redirectPort`, `directPort`, `localProxyAuth` (`inbound_ports.go`); NG `pref_socks_{port,username,password,enable_udp}`, `pref_dynamic_socks_port`, `pref_enable_local_proxy` |
| IPv6 preference | disable / prefer → DNS strategy, TUN v6 address and `::/0` | HA `ipv6Mode` (`ipv4_only, prefer_ipv4, prefer_ipv6`); NG `pref_ipv6_enabled`, `pref_prefer_ipv6` |
| TUN tuning | MTU, stack, strict route, excluded ranges, HEV | HA `mtu`, `tunImplementation` (among others system/gvisor/mixed/sing15), `strictRoute`, `autoRedirect`, `tunExcludeRanges`; NG `pref_vpn_mtu`, interface address, `pref_use_hev_tunnel_v2` |
| Append HTTP proxy to VPN | Android 10+ `Builder.setHttpProxy` (native) | `NG/service/CoreVpnService.kt:251` |
| Per-app proxy | include or exclude packages → `VpnService.addAllowed/DisallowedApplication` (SB `include_package`/`exclude_package`, verify) | `CoreVpnService.kt:270-293`; HA `VPNService.kt:103-191`, `features/app_based_routing/` |
| Subscription fetch | download, detect format, parse links | NG `handler/AngConfigManager.kt`, `fmt/*.kt`; HA `features/profile/data/profile_parser.dart` |
| Subscription headers | `subscription-userinfo` (upload, download, total, expire), `profile-title` (plain or `base64:`), `profile-update-interval`, `content-disposition`, `support-url`, `profile-web-page-url` | HA `profile_parser.dart:121-134, 430-580` (tolerant parser). NG `handler/SubscriptionInfoParser.kt` reads userinfo and title; a grep for `profile-update-interval` in NG found nothing |
| Subscription auto update | periodic refresh, then test, sort, prune | NG `handler/SubscriptionUpdater.kt`, `pref_update_subscription`, `pref_auto_test_after_update_subscription`; HA update interval |
| Server-list filtering | keep/drop by name, protocol, country; dedupe; drop insecure | HA `profile_parser.dart:80-119`, `HC/v2/config/proxy_filter.go` |
| Protocols | NG: VMess, VLESS, Trojan, SS, SOCKS, HTTP, WireGuard, Hysteria, Hysteria2, MASQUE, custom (`enums/EConfigType.kt`). HA: also TUIC, Naive, ShadowTLS, SSH, AWG, Mieru, Juicity, ShadowQUIC, SSR (`lib/singbox/model/singbox_proxy_type.dart`) | as listed |
| Real delay vs TCP ping | real = HTTP request through a temporary core; TCP = socket connect | NG `CoreNativeManager.kt:77-79` (`Libv2ray.measureOutboundDelay`), `RealPingWorkerService.kt:131`, `CoreServiceManager.kt:332-340`, TCP `handler/SpeedtestManager.kt:28`, `pref_delay_test_url`, `pref_real_ping_concurrency` |
| Auto-select / load-balance | SB `urltest`/`selector`; XR `balancers` + `observatory`/`burstObservatory` (verify) | HA `DefaultProxy` (among others: lowest, stable, spread, first-alive, gaming, streaming, speed), `connectionTestUrl`, `urlTestInterval`, RPC `SelectOutbound`, `UrlTest` (`builder.go:24-50, 217-300`); NG POLICYGROUP (`CoreConfigManager.kt:191-447`), `pref_observatory_*` |
| Chain / detour | SB `detour`, XR `sockopt.dialerProxy` | NG PROXYCHAIN (`CoreConfigManager.kt:310-364`); HA `features/chain`, `HC/v2/config/chain.go` |
| WARP / Psiphon | WARP WireGuard endpoint as detour (modes "unblocker" and "extra security"; hop order not verified) | HA `ChainStatus`, `extraSecurity*`, `unblocker*`; `HC/v2/config/warp.go`; RPC `GenerateWarpConfig` |
| Kill switch / always-on | block traffic when the tunnel drops → native only | HA `killSwitch*`, Android `bg/KillSwitch.kt`, iOS `includeAllNetworks`, WFP/nft/pf; Android always-on via manifest metadata |
| Auto-reconnect on network change | follow the default network → native `NetworkCallback` / `NWPathMonitor`, SB `auto_detect_interface` (verify) | HA `bg/DefaultNetworkMonitor.kt`; NG `service/NetworkMonitor.kt`; FV `TunnelPhysicalPathObserver.swift` |
| Speed test | download/upload through the proxy | HA RPC `DownloadTest`/`UploadTest`, `uploadTestSize`, `speedTestParallel`, `realSpeedTest` |
| Geo asset management | pick source, download, update | NG `pref_geo_files_sources`, GitHub releases URL (`AppConfig.kt:132`); HA remote `rule_set` URLs |
| Connection / IP info | exit IP, country | NG `SpeedtestManager.kt:56`, `pref_ip_api_url` (`api.ip.sb/geoip`); HA `ipinfo-url` profile header |
| Connections list | live connections via Clash API | HA `enableClashApi`, `clashApiPort`, `findProcess`, `features/connections` |
| Tile / widget / boot / automation | native entry points that start the last config | NG `QSTileService.kt`, `WidgetProvider.kt`, `BootReceiver.kt` (also `MY_PACKAGE_REPLACED`), `TaskerReceiver.kt`; HA `TileService.kt`, `ShortcutActivity.kt` (CONNECT/DISCONNECT intents), `BootReceiver.kt`, iOS widgets and intents, desktop `features/auto_start` |
| Traffic in notification | speed in the persistent notification → XR `stats` + `policy` / SB v2ray or clash API | NG `pref_speed_enabled` (`CoreConfigManager.kt:104-118`); HA `ServiceNotification.kt` |
| Logs and log level | stream core log, set level → `log.loglevel` / `log.level` | NG `pref_core_loglevel`; HA `logLevel`, RPC `LogListener` |
| Others | root mode / LAN router, tproxy (NG `CoreRootService.kt`, HA `ServiceMode.router`); browser dialer (NG `DialerNativeService.kt`); hysteria port hopping (NG `pref_hysteria_port_hopping_interval`); leak test and network check (HA `features/leak_test`, `network_check`) | |

---

## Ranked: 12 features for a plugin exposing `connect(config)`

"Dart" = config generation or Dart code only. "Native" = per-platform code.

| # | Feature | Cost |
|---|---|---|
| 1 | Routing presets + custom rules (LAN, region, ads) with geo assets | Dart, medium: generators for both cores; Xray also needs geo files downloaded to a native asset dir |
| 2 | Subscriptions: fetch, parse, `userinfo` / title / update-interval headers | Dart, low |
| 3 | Real-delay ping (batch, bounded concurrency) and TCP ping | TCP: Dart, low. Real delay: native, medium (temporary core per test) |
| 4 | DNS options (remote, direct, DoH, fake DNS, IPv6 preference) | Dart, medium |
| 5 | TLS fragment, noise, mux, sniffing | Dart, low (depends on core version) |
| 6 | Auto-select / load-balance groups, manual node switching, group delays | Group config: Dart, low-medium. Live status and switching: native, medium-high (core API) |
| 7 | Per-app proxy (Android) | Native, low. Not practical on iOS |
| 8 | Auto-reconnect on network change + crash restart | Native, medium (all platforms) |
| 9 | Kill switch / always-on | Android always-on: low. iOS/macOS `includeAllNetworks`: medium. Windows WFP, Linux nft: high |
| 10 | Allow LAN, local ports, local proxy auth | Dart, low (desktop system proxy must handle the port and credentials) |
| 11 | Quick tile, boot auto-start, notification stats and actions | Native, medium (needs a persisted last config) |
| 12 | Chain / detour proxy, then WARP | Chain: Dart, low. WARP: Dart plus registration API, medium |
