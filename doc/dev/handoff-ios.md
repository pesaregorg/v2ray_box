# iOS hand-off (v2ray_box 2.0)

State of the iOS area, what was proven and how, the steps an app developer
needs, and the device test plan.

## 1. Decision: one packet tunnel extension per engine

Link test of section 6.2 (Xcode 27.3, Libbox v1.14.11, LibXray v26.12.22, both
built by `scripts/apple/`), a small Objective-C program linked against one or
both frameworks:

| Linked | device (link) | simulator (link) | simulator (run, twice each) |
|---|---|---|---|
| LibXray | ok | ok | `runXray` for 30 s, 14 MB footprint |
| Libbox | ok | ok | `CheckConfig` 30 times, 17-19 MB footprint |
| both | links, `ld` warns about duplicate `_crosscall2`, `__cgo_topofstack`, `__cgo_panic` | same | dies: `fatal error: cgo callback before cgo call` |

The linker keeps one copy of the cgo entry points, so calls into one Go runtime
enter the other. libXray's README forbids the combination too. A dual-core app
has **two extension targets**; a single-core app has one. `XrayTunnel.swift` and
`SingboxTunnel.swift` both define `PacketTunnelProvider`, so adding both to one
target is a compile error.

## 2. Layout

| Path | Contents |
|---|---|
| `ios/v2ray_box/Sources/v2ray_box/` | the plugin (CocoaPods and SPM use the same sources); links no core |
| `ios/v2ray_box/Package.swift`, `ios/v2ray_box.podspec` | iOS 15.0, privacy manifest |
| `ios/PacketTunnel/` | sources apps add to their extension targets, plus `Info.plist`, entitlements and privacy manifest templates |
| `.../TunnelShared.swift` | compiled into the plugin **and** every extension (App Group storage, messages) |
| `ios/PacketTunnel/LibboxAuxCore.swift` | optional, for the app target |
| `scripts/apple/build_ios_lib{singbox,xray}.sh` | build the frameworks into `ios/Frameworks/` |
| `scripts/apple/copy_ios_tunnel.sh` | copies the extension sources into an app |
| `example/ios/TunnelTests/`, `example/ios/RunnerTests/` | Swift tests |
| `example/lib/dev/platform_harness.dart` | temporary harness (`flutter run -t lib/dev/platform_harness.dart`); delete it when the new example exists |

How it works: `start` writes the request to `<App Group>/v2ray_box/last_request.json`
(excluded from backup, readable after the first unlock) and starts the tunnel;
the extension always reads that file, so on-demand starts and starts from the
Settings app take the same path. The app polls the extension once per second
with a provider message, only while something listens to stats or logs. The
extension records the reason of a failure in the App Group; a session that ended
without one is reported as `core_crashed`. The traffic total is saved on every
poll and every 60 s.

Build notes: the scripts set `GOPROXY=https://proxy.golang.org,direct` for their
own process (override: `CORE_GOPROXY`), because commits pinned by sing-box
(`cronet-go`) are gone from git. `go.sum` verification stays on. No script
touches `~/go/bin`.

## 3. Setup steps for an app developer (for the docs agent)

1. Build the core(s) from the app root:
   `<package>/scripts/apple/build_ios_libxray.sh` and/or `build_ios_libsingbox.sh`.
   Output: `ios/Frameworks/LibXray.xcframework`, `Libbox.xcframework` (116 MB and
   382 MB on disk; keep them out of git). Needs Xcode and Go 1.21+.
2. Copy the sources: `<package>/scripts/apple/copy_ios_tunnel.sh xray singbox aux`
   (only the parts wanted). Repeat after every plugin upgrade.
3. Xcode, once per engine: File > New > Target > Network Extension > Packet
   Tunnel, language Swift, named `XrayTunnel` / `SingboxTunnel`. Delete the
   generated Swift file and use the copied folder. Minimum deployment iOS 15.0.
   Build settings of the target:
   - `INFOPLIST_FILE` = `XrayTunnel/Info.plist`, `GENERATE_INFOPLIST_FILE` = `NO`,
     and `Info.plist` must not be in Copy Bundle Resources
   - `CODE_SIGN_ENTITLEMENTS` = `XrayTunnel/PacketTunnel.entitlements`
   - `V2RAY_BOX_ENGINE` = `xray` or `singbox` (becomes `V2rayBoxEngine` in `Info.plist`)
   - `DEAD_CODE_STRIPPING` = `YES`; Libbox does not link without it
   - base configuration: an `.xcconfig` that contains only `#include "Generated.xcconfig"`
     (the example has `Flutter/Tunnel.xcconfig`), for `FLUTTER_BUILD_NAME` / `_NUMBER`.
     Not `Debug.xcconfig`: with CocoaPods it links the app's pods into the extension
4. Link the framework to its extension target, **Do Not Embed** (both are static).
   Other Linker Flags: Xray `-lresolv`; sing-box `-lresolv -lc++ -framework CoreText -framework UIKit`.
5. Set `V2RAY_BOX_APP_GROUP` = `group.<your id>` as a project-level build setting.
   Runner and every extension: capabilities App Groups (that group) and Network
   Extensions (Packet Tunnel). Runner's entitlements have the same two keys as
   `PacketTunnel.entitlements`.
6. Runner's `Info.plist`: `V2rayBoxAppGroup` = `$(V2RAY_BOX_APP_GROUP)`, or pass
   `IosOptions(appGroup: ...)`. Extension bundle ids are found automatically and
   can be overridden in `IosOptions`.
7. Runner > Build Phases: "Embed Foundation Extensions" above "Thin Binary",
   otherwise Xcode reports a dependency cycle.
8. Optional, real-delay ping and config validation inside the app (about 80 MB):
   add the `aux` files and `Libbox.xcframework` (Do Not Embed, sing-box linker
   flags) to Runner, and in `AppDelegate`, before plugins are registered:
   `V2rayBoxPlugin.auxCore = LibboxAuxCore()`.
9. Bundle ids must be registered with the Network Extensions capability; a free
   Apple ID cannot sign it. App Store review requires an organisation account
   for VPN apps.

Changed from 1.x: no `Libbox` in the plugin pod and no Podfile symlink hook;
one extension became one per engine; `AppGroupIdentifier` in the extension's
`Info.plist` is gone (the app passes the group), the app key is
`V2rayBoxAppGroup`; the keychain group is not needed; the 1.x
`PacketTunnelProvider.swift` must be replaced, it does not work with 2.0; the
config is ready-made from Dart; minimum iOS 15.0; `scripts/build_ios_*` moved to
`scripts/apple/`, `--apple-tool` and `--singbox-apple-dir` are gone and the
default refs are pinned.

## 4. What the Dart config builder must know

- sing-box, VPN: the `tun` inbound is the authority for addresses, routes, DNS
  and MTU. `TunSpec` is ignored, so **LAN bypass must be `route_exclude_address`**
  in the config. Without an IPv6 address in `address`, IPv6 capture relies on
  what upstream's own client does; adding one is safer.
- Xray, VPN: `TunSpec` is the authority. IPv6 is always routed into the tunnel,
  also when `address6` is null, so that it cannot leak. With IPv6 off, add a
  rule that blocks `::/0`.
- Xray: add `"libxray.conntrack": "true"` to the root `env` on iOS. The extension
  then closes stale connections when the network changes; without it nothing
  breaks, old connections just time out. libXray wants it on the process's first
  `runXray`.
- Auxiliary sing-box: set `route.auto_detect_interface: true`; the platform then
  binds to the physical interface and measures past a running tunnel.
- Stats: Xray needs the `metrics` listener; for sing-box `StatsSpec` is not used.
- `validate_config` and `start_aux` accept only `singbox`; otherwise `unsupported`.

## 5. What was verified

Ran (iOS 27.3 simulator): the link test above; the Xray core code in proxy mode
with real traffic, counters, logs, `resetConnections`, a second start in the same
process, error classification; Xray reading and answering packets on a descriptor
passed as `xray.tun.fd` (a socket pair, ICMP echo); the sing-box core code in
proxy mode with real traffic, counters and logs over libbox's command socket,
twice in a process, error classification; settings, routes, storage, log buffer,
speed, status mapping, options and extension discovery; through Flutter: `setup`,
`get_*`, settings, `validate_config`, `start_aux` / `busy` / `stop_aux` with real
Libbox and an HTTP request to the internet through the auxiliary instance, and a `start` that fails cleanly (`permission_denied`, back to `stopped`;
the simulator has no VPN service).

The four harness configs pass `xray run -test` and `sing-box check` of the pinned
desktop cores.

Built: both frameworks from the scripts; the example with both extensions for the
simulator (debug) and for a device (release, `--no-codesign`), with SPM and with
CocoaPods. The builds ran in a copy of this branch with a stub Android plugin
class, because `pubspec.yaml` names a class that is on the Android branch.

Compiled, **never run**: everything that needs a real tunnel. That is
`TunnelProvider` as a whole, `NETunnelProviderManager` control, provider messages,
utun discovery, applied network settings, `openTun`, on-demand, kill switch,
replacing a connection, crash and revocation alerts, network change, and memory
use inside the extension limit.

`pod lib lint` fails in this environment on the `Flutter` pod's own deployment
target (11.0) with Xcode 27.3, not on this pod.

## 6. Device test plan

Preparation: iPhone with iOS 15 or later, paid developer team, own bundle ids and
App Group; both frameworks in `example/ios/Frameworks`; `flutter run --release
-t lib/dev/platform_harness.dart`. The harness configs use a direct outbound: they
prove the tunnel, the public IP does not change. Put a real server into the
harness for the last step.

| # | Step | Expected |
|---|---|---|
| 1 | Fresh install, tap `xray vpn`, allow | permission dialog; `starting`, `started`; VPN icon; web pages load |
| 2 | Same, refuse the dialog | `permission_denied`, status `stopped` |
| 3 | Browse while connected | one `stats` line per second with plausible speed; Xray `log:` lines |
| 4 | `stop` | `stopping`, `stopped`, no alert, web pages load |
| 5 | Repeat 1, 3, 4 with `singbox vpn` | same; stats also carry connection counts |
| 6 | `xray vpn`, then `singbox vpn` without `stop`, and back | `starting`, `started`, never `stopped` in between; one entry in Settings > VPN |
| 7 | `xray proxy` / `singbox proxy` | VPN icon, but normal traffic does not pass through; the local port (21809 / 21808) works as a proxy |
| 8 | Airplane mode on and off, Wi-Fi to cellular while connected | traffic resumes within a few seconds, both engines |
| 9 | Close the app while connected, open it, tap `queries` | status `started`, session text, stats resume, total grew |
| 10 | Turn the VPN on in the Settings app with the app closed | connects with the last request |
| 11 | `on demand` on, connect, reboot the phone, unlock | tunnel comes back without the app; `stop` in the app keeps it off |
| 12 | `kill switch` on, connect both engines | traffic works, local network reachable, push notifications arrive |
| 13 | Activate another VPN app while connected | status `stopped`, alert `revoked` |
| 14 | Break the config in the harness (unknown protocol) | alert `invalid_config` with the core's text, status `stopped` |
| 14b | Remove the App Group from one extension's entitlements, start that engine | status `stopped`, alert `start_failed` that names the App Group (iOS 16+) |
| 15 | Large download and a speed test for 5 minutes per engine; watch the extension's memory in Xcode or Console (`jetsam`) | stays below 50 MB, no `core_crashed` |
| 16 | IPv6 network, test-ipv6.com with `xray vpn` | no request reaches the network outside the tunnel |
| 17 | `aux` while connected and while stopped | valid is empty, invalid has text, second is `busy`, fetched is an HTTP status other than 502 both times |
| 18 | Real server config, both engines | public IP is the server's; no DNS leak |

## 7. Known gaps

- No Xray inside the app: Xray-only profiles (such as XHTTP) get a TCP ping on iOS.
- Core versions are null in `get_core_info` until that engine ran once, except
  sing-box when Libbox is linked into the app.
- libbox's sleep/wake hooks are not used; pausing on sleep would need the
  screen-state notification the official client observes.
- Up to 60 s of the traffic total is lost when iOS kills the extension while the
  app is not polling.
- While a tunnel is up, the auxiliary core binds to the first interface that is not
  a `utun`. macOS lists it that way; that iOS does too is unproven (test 17).
- libbox writes its own copy of the config into `<data dir>/singbox`
  (App Group, excluded from backup).
