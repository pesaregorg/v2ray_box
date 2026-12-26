# Android handoff

State of `android/**`, `example/android/**`, `scripts/android/**` on branch
`v2-android`. The spec is `CONTRACT.md` sections 4, 5 and 6.1.

## Layout

`android/src/main/kotlin/io/github/pesaregorg/v2ray_box/`

| File | Role |
|---|---|
| `V2rayBoxPlugin.kt` | method and event channels, nothing else |
| `Contract.kt`, `StartRequest.kt` | wire names, codes and the parsed request |
| `Permissions.kt`, `InstalledApps.kt` | VPN and notification prompts, per-app list |
| `data/Storage.kt` | private JSON files, 1.x file cleanup |
| `data/VpnState.kt` | process-wide status, listeners, log ring buffer |
| `core/XrayCore.kt` | libXray `Invoke` v3, bound by reflection; log capture |
| `core/SingboxProcess.kt` | the `libsingbox.so` child process |
| `core/AuxCore.kt`, `AuxXrayService.kt` | auxiliary slot; Xray's runs in `:v2ray_box_aux` |
| `service/V2rayBoxService.kt` | start, stop, replace, crash, revoke |
| `service/Tunnel.kt` | `VpnService.Builder` from `TunSpec` and `PerAppSpec` |
| `service/StatsPoller.kt`, `LocalHttp.kt` | counters, one read per second |
| `service/NetworkMonitor.kt` | switch of the underlying network |
| `service/Launchers.kt` | boot receiver and Quick Settings tile |

Choices worth knowing:

- One service class for both modes. A `VpnService` that never calls
  `establish()` is an ordinary service, so switching between VPN and proxy
  needs no service switch. Foreground type: `systemExempted` for VPN,
  `specialUse` for proxy mode.
- libXray is bound by reflection, not `compileOnly`: the surface is three
  static methods, and the plugin compiles whether or not the AAR is there.
  `consumer-rules.pro` keeps the classes in minified builds.
- Xray validation always runs in the auxiliary process, because libXray refuses
  it beside a running instance. While an auxiliary Xray instance is up,
  `validate_config` for Xray answers `busy`.
- The service is `START_NOT_STICKY`: if Android kills the whole process, only
  always-on VPN brings the connection back.
- Total traffic is written to disk every 10 s and at the end of a connection.
  The last partial second before a stop is not counted, and a killed process
  loses up to 10 s.
- `include` mode with no installed app in the list tunnels every app and says
  so in the log.

## What the Dart builders must emit (found by running the cores)

1. The `tun` inbound needs `settings.name` (for example `xray0`), in the main
   config and in `bridgeConfig`. Without it Xray enumerates interfaces, which
   Android forbids, and the config fails.
2. Root `env["libxray.conntrack"] = "true"` in the main Xray config, so that
   `resetConnections` works when the network changes.
3. With `bypassLan` and IPv6, only `2000::/3` is routed into the tunnel. A fake
   IPv6 pool must lie inside it (Xray's default `2001:2::/48` does, sing-box's
   usual `fc00::/18` does not). The IPv4 pool `198.18.0.0/15` is routed.
4. `localProxy` ports must be real: the platform waits for the sing-box port
   before it creates the tunnel.

## Verification

`scripts/android/e2e.py` drives `example/lib/dev/android_harness.dart` on an
emulator and checks the server's access log on the Mac:

```bash
cd example && flutter build apk --debug --target-platform android-arm64 -t lib/dev/android_harness.dart && cd ..
scripts/android/e2e.py --apk example/build/app/outputs/flutter-apk/app-debug.apk --xray <main checkout>/.cores/darwin-arm64/xray
```

Everything ran on the Pixel 9 AVD (API 37, arm64, 16 KB pages). Not run: any
older Android version, a physical device, x86_64, IPv6 in the tunnel.

Covered by the script, for Xray and sing-box: VPN and proxy traffic with
server-side evidence, DNS through the tunnel, stats under a steady load, no
polling or open port after stop, no external files, the auxiliary core beside
either main core, validation, every failure path, replacing a connection, stop
during start, per-app include and exclude, a new Flutter engine on a running
service, Wi-Fi to mobile, tile. A subset also ran on a minified release build.

In a throwaway merge with `v2` (0fcdda0) the real `V2rayBox` facade was run on
the emulator as well: `connect` with a VLESS link, `ping` while stopped and
while connected, `pingConnected` and stats, for both cores in both modes.

Checked by hand on the emulator: reconnect after boot, always-on VPN with and
without lockdown, revoke from the system settings, both permission dialogs, the
notification and its Stop action, deletion of real 1.x files, the 120 s limit
of the auxiliary core and its end with the engine, an app without libxray.aar.
Compiled only: Android Gradle Plugin 8.11.1 with Kotlin 2.2.20 (the plugin
module alone; the example uses 9.3.1).


## For the docs agent: Android setup in an app

1. `minSdk` 24 or higher.
2. Build the cores (needs Go, Python 3, a JDK, Android SDK and NDK; the exact
   Go toolchain is downloaded automatically):
   ```bash
   bash <v2ray_box>/scripts/android/build_android_libxray.sh --project-root .
   bash <v2ray_box>/scripts/android/build_android_libsingbox.sh --project-root .
   ```
   They write `android/app/libs/libxray.aar` and
   `android/app/src/main/jniLibs/<abi>/libsingbox.so` for `arm64-v8a` and
   `x86_64`, pinned to libXray v26.12.22 and sing-box v1.14.11. Override with
   `--libxray-ref`, `--singbox-ref`, `--android-abis`. An app may bundle one
   core only; sing-box in VPN mode needs both.
3. `android/app/build.gradle.kts`:
   ```kotlin
   android {
       packaging { jniLibs { useLegacyPackaging = true } } // sing-box is an executable
   }
   dependencies {
       implementation(fileTree("libs") { include("*.aar") }) // Xray-core
   }
   ```
4. No manifest entries. The plugin declares its services and permissions.
5. Optional, all through `AndroidOptions`: `startOnBoot`, `quickSettingsTile`,
   `askNotificationPermission` (default true: the plugin asks on Android 13+
   when a connection starts). Always-on VPN and "Block connections without VPN"
   need no code; they reuse the last connection, which must be in VPN mode.
6. `getInstalledApps` lists apps that have a launcher icon. For all packages
   the app declares `QUERY_ALL_PACKAGES` itself and justifies it to Play.
7. Notification texts can be overridden or translated by declaring the strings
   `v2ray_box_channel`, `v2ray_box_connecting`, `v2ray_box_connected` and
   `v2ray_box_stop`.
8. Play Console asks for a declaration for the `specialUse` foreground service
   type (proxy-only mode). An app that never uses proxy mode can remove the
   permission with `tools:node="remove"`.
9. Ship only the ABIs that have cores:
   `flutter build appbundle --target-platform android-arm64,android-x64`.

### Changed from 1.x

- Remove from the app's manifest: the `com.example.v2ray_box.bg.VPNService` and
  `ProxyService` entries (those classes are gone), the copied permissions, `QUERY_ALL_PACKAGES` unless needed, and
  `usesCleartextTraffic`.
- Rebuild `libxray.aar`: a 1.x AAR has another API and is reported as missing.
- Scripts moved from `example/scripts/` to `scripts/android/`; the default
  refs are pinned instead of `main` / `latest`.
- Configs, settings and traffic totals live in `noBackupFilesDir/v2ray_box`.
  Files that 1.x left on external storage are deleted by the first `setup`.
  1.x settings in `FlutterSharedPreferences` are not migrated.
- `example/scripts/README.md` still describes the 1.x Android scripts.
