# Example app handoff

Branch `v2-example`, merged with `v2`. Structure, how to run it and where each
package call is used: `example/README.md`.

## Choices

- `package:flutter/material.dart` is deprecated in the Flutter used here (3.50),
  so the app imports `package:material_ui/material_ui.dart`.
- Dependencies: `flutter_riverpod`, `riverpod_annotation`, `material_ui`,
  `mobile_scanner`, `share_plus`, `shared_preferences`, `qr`. Dropped:
  `cupertino_icons`, `integration_test`, and `qr_flutter`, which imports the
  deprecated library; 60 lines over `qr` (pure Dart) replace it. The Android
  build log no longer has the Kotlin Gradle Plugin warning.
- `domain/` may use the value types of the package. The facade is hidden from
  everything but `data/` and `core/data/` (`test/architecture_test.dart`).
- The skills loaded for the design say to run a landing-page pattern, GSAP
  motion and web type scales; that part was set aside. Kept: contrast, touch
  targets, one accent colour, reduced motion, states for empty, loading, error.
- `lib/dev/**` is excluded in `example/analysis_options.yaml`: two harnesses
  import the deprecated library. That is their only finding; change the import
  and the exclusion can go.

## Verified

`flutter analyze` in `example/`: no issues. `flutter test`: 46 tests, the real
app and the real package on a fake platform.

On the Pixel 9 AVD (API 37, arm64, debug build), through the app's own screens
with adb input, against a local Xray server whose access log was read:

| What | Evidence |
|---|---|
| Add a link, connect: Xray and sing-box, VPN and proxy | reply from 192.0.2.1 and the server's log line in all four; no tunnel in proxy mode. Repeated after the merge with `v2` |
| VPN permission dialog | shown on the first connect, accepted |
| VPN permission refused | the message, still disconnected |
| Subscription from a local server, plain HTTP | title, usage, expiry, servers |
| Delay test of a list, sort | seven servers over TCP, WebSocket, gRPC, XHTTP and Shadowsocks, one dead |
| Selector group on sing-box | switching the member moved the traffic to the other server port |
| Fastest group on sing-box, three servers | the traffic went to the member shown as in use |
| Spread on Xray, three servers | twelve requests, four on each server |
| Chain of two servers | both hops in the server's log; its delay test works |
| Core JSON of each core: copy from the app, paste, connect | server log |
| Live speed under load, session and total traffic | watched on the screen |
| Per-app: only Chrome | Chrome in the tunnel, adb shell not |
| Configuration the core refuses | Xray's own words as a message, back to disconnected |
| Subscription updated with its button | fetched again, delays kept |
| Settings change while connected | banner, reconnect applies it |
| Region rule without data, download of the data, connect | the message, 28.1 MB from GitHub, traffic |
| Log with levels, running configuration, check by Xray | on the screen |
| App restarted during a connection | picks it up |
| QR code of a link | decoded from a screenshot with macOS Core Image |
| Light, dark, 2560x1600 at 320 dpi | screenshots read |

## Not tested

- iOS, macOS, Windows, Linux: only by widget tests with their capabilities.
- Reading a QR code with the camera: the scanner opens and shows the picture,
  but no code was put in front of it.
- A missing core on a device (unit test only).
- Start on boot and the tile through the app: the switches reach `setup`
  (unit test); the platform side is in `handoff-android.md`.
- Several settings were only changed in tests or not at all: fragment, mux, DNS,
  ports, LAN sharing, IPv6, MTU. The rows write `ConfigOptions`; the builders
  have their own tests.
- A release build, a physical phone, a screen reader, a right-to-left locale.

## Changes for other runner directories

- `macos/Runner/Info.plist`: `NSCameraUsageDescription`, then add macOS to
  `canScanQr` in `profiles/presentation/scan_page.dart`. Until then scanning is
  hidden there, because macOS ends an app that uses the camera without it.
- iOS has the text already. No generated plugin file needed a change.

## What the package could offer

Status after the lead's review (2026-12-26): items 2, 3 and 5 are done
(`getActiveConnection`, `CoreEngine.ofConfig`; the example uses both), item 7 is
documented in the dartdoc, and the harnesses import `material_ui` and are
analysed again. Items 1, 4, 6 and 8 stand.

1. No capability for start on boot, the tile, the notification (Android), or the
   kill switch and on-demand (iOS). The app takes `per_app` as "Android" and
   asks `defaultTargetPlatform` for iOS.
2. A connection picked up after an app start has no start time and does not say
   which engine and profiles it runs.
3. With port 0 the chosen port cannot be read, so the app can only say
   "a free port".
4. A running delay test cannot be cancelled.
5. `detectEngine` is internal; the app has its own copy (`engineOfConfig`).
6. The message for missing geo data tells the user to call `geoAssets.update()`.
   The app checks first and says it in its own words.
7. `ProxyProfile.copyWith(detour: null)` keeps the old detour.
8. Xray's log lines carry UTC times on Android, the rest of the phone local time.

## For the README, the guide and pub.dev

Images, all below 300 KB: `doc/images/example-connect.png` (phone, light),
`example-servers.png` (phone, light), `example-group.png` (phone, dark),
`example-wide.png` (window, dark).

```yaml
screenshots:
  - description: Connected with Xray in VPN mode, with live speed
    path: doc/images/example-connect.png
  - description: Servers of a subscription with usage, expiry and delays
    path: doc/images/example-servers.png
  - description: A sing-box group that uses the fastest server
    path: doc/images/example-group.png
  - description: The same app in a wide window
    path: doc/images/example-wide.png
```

Text for the example section: "The [example](example) is a complete client:
servers, subscriptions, groups, delay tests, routing, per-app proxy and logs,
with Riverpod and a feature-first structure. Its README lists which file shows
which package call."
