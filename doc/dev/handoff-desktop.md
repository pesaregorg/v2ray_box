# Hand-off: desktop (branch `v2-desktop`)

For the lead, and for the docs and example agents. macOS, Windows and Linux
share one Dart implementation; there is no native plugin code any more.

## What exists

| Part | Where |
|---|---|
| `V2rayBoxDesktop`: status, start / stop / replace, auxiliary core, logs, traffic, settings | `lib/src/platform/desktop/v2ray_box_desktop.dart` |
| Running a core, unprivileged and elevated | `core_process.dart` |
| System proxy (macOS, GNOME, KDE, Windows) and macOS DNS, with the way back | `system_settings.dart` |
| Private files of a running app, clean-up after a crash | `run_directory.dart` |
| Finding the executables, versions | `core_locator.dart` |
| Windows calls through `dart:ffi` | `win32.dart` |
| `dart run v2ray_box:setup` | `bin/setup.dart`, `lib/src/setup/**` |
| Harness for a built app | `example/lib/dev/desktop_harness.dart` (delete with the new example) |

### How it works

- **No core outlives the app.** On macOS and Linux a core runs behind a short
  `sh` script. The script passes the configuration on from its standard input
  and then waits on that same pipe: when it closes, because the app stopped the
  core or because the app died in any way, the core is ended. On Windows a job
  object does this.
- **System settings come back** the same way: a helper process holds the
  commands that undo the change and runs them when its pipe closes. For a power
  cut they are also recorded in `<data>/run/<pid>/restore.json`, and the next
  start runs them.
- **VPN mode** asks for the password on every connect and every restart. The
  elevated script watches a file and the app's process id. Without a prompt:
  app running as root / administrator, or on Linux a core with
  `cap_net_admin`.
- **macOS DNS in VPN mode**: neither core changes the system resolver, and a
  resolver on the LAN has a more specific route than the tunnel. The elevated
  script sets `TunSpec.dnsServers` on all network services and restores them.
  This is done for sing-box too, not only for Xray.
- **Password on the local ports plus system proxy**: `connect` throws
  `unsupported`. No operating system passes such a password on reliably, and
  connecting without the proxy would look protected while programs go around it.
  `ConfigOptions.systemProxy` is **on by default**, so an app that offers
  `proxyUsername` has to turn it off, or say so.
- **Linux without GNOME or KDE settings**: no `system_proxy` capability; the
  connection starts, with an alert of type `unknown` that says so.
- The data directory is `<per-user application data>/<executable name>/v2ray_box`.
- `DesktopOptions.elevationPrompt` is new: the text of the macOS password prompt.

## What was verified, and how

| | macOS (this Mac, arm64) | Linux (arm64 container) | Windows |
|---|---|---|---|
| Proxy mode, both cores, through the public API | ran end to end | ran end to end | never run |
| Stats, logs, ping, auxiliary core, crash, replace | ran | ran | never run |
| App killed with SIGKILL: core ends, settings return | ran | ran | never run |
| System proxy, set and restored | ran in the built app, all services compared before and after | ran with real `gsettings`, `kwriteconfig5`, `kwriteconfig6`, no desktop session | commands unit-tested with fakes |
| VPN mode, traffic through a real tunnel | **never run** (needs root) | ran, both cores: as root, with file capabilities, and elevated through `sudo` | never run |
| Elevated script | ran without elevation | ran through `sudo` | logic ran in PowerShell 7 on Linux; not in Windows PowerShell 5.1 |
| Password prompt | AppleScript compiled; prompt never shown | `pkexec` never run | UAC never run |
| Bundled cores in a built app | debug build ran; `codesign --verify --deep --strict` passes; also ran in the App Sandbox (proxy mode) | release build ran under Xvfb | CMake block written, never built |
| `v2ray_box:setup` | ran for all six targets, checksums matched | tests only | never run there |

Not checked anywhere: x64 (only downloaded), notarization, a Developer ID
signature, release builds on macOS, a real systemd-resolved (a stand-in for
`resolvectl` was used), IPv6 in the tunnel, sleep and network changes.

First things to try on Windows: `connect` in proxy mode and closing the window
(does the core end?), the system proxy, then VPN mode as administrator, then with
the UAC prompt. Watch for console windows flashing up.

## Changes needed in the Dart core

1. **Xray on Linux, VPN mode: traffic can bypass the tunnel without an error.**
   The builder writes `autoSystemRoutingTable: ["0.0.0.0/0"]`. Xray adds that
   route with metric 1, which loses against a default route with metric 0
   (containers, static and `ifupdown` set-ups). NetworkManager uses 100 and
   more, so there it works. Write `0.0.0.0/1` and `128.0.0.0/1` (and `::/1`,
   `8000::/1`) on Linux: verified in `tunnel_test.dart`. macOS needs no change,
   Xray splits the route itself there; Windows was not looked into.
2. **Xray on Linux needs systemd-resolved**, because the builder always writes
   `autoSystemDnsToGateway: true`; without `resolvectl` the core refuses to
   start. Debian, for one, does not install it by default. The error now says to
   use sing-box. Leaving the option out needs another way to handle a DNS server
   on the LAN.
3. With `ipv6Mode: disable` (the default) only IPv4 routes are written. Seen in
   the source, not tested: on a network with IPv6, IPv6 traffic may leave outside
   the tunnel (Xray on Linux and macOS, sing-box on macOS).
4. Xray's counters miss the first piece of upload of every VLESS connection
   (seen: 0 bytes up for small requests). Upstream behaviour, not changed here.
5. The auxiliary core of a real-delay ping runs through the tunnel in VPN mode,
   so its delays include the connected server. Not checked further.
6. The root `.gitignore` has entries for 1.x core files under
   `example/{macos,linux,windows}`; `setup` writes its own `.gitignore`.

## Setup steps for the guide

In the app's directory, after adding or upgrading `v2ray_box`, and on every
machine that builds the app (CI too):

```sh
dart run v2ray_box:setup macos     # or windows, linux
```

It downloads the pinned official releases, checks their SHA-256, puts them into
`<platform>/cores` (ignored by git), and changes the runner project once: commit
that change (`project.pbxproj` or `CMakeLists.txt`). Options: `--core xray` or
`--core sing-box` for one core (about half the size or less),
`--arch x64|arm64|universal`, `--force`.

**macOS**
- Default is universal: about 67 MB for Xray and 151 MB for sing-box.
  `--arch arm64` halves that, for apps that do not support Intel.
- The cores go to `Contents/Helpers` and are signed with the app's identity and
  the hardened runtime by a build phase; nothing to do by hand.
- The Flutter template turns the App Sandbox on. In the sandbox only proxy mode
  without the system proxy works. For VPN mode and the system proxy set
  `com.apple.security.app-sandbox` to `false` in both
  `macos/Runner/*.entitlements`. Such an app cannot go to the Mac App Store.
- Keeping the sandbox: also add `com.apple.security.network.client` and
  `com.apple.security.network.server`.
- No NetworkExtension entitlement and no packet tunnel target is needed. Remove
  those that 1.x asked for.
- VPN mode asks for an administrator's password on each connect.
- If another VPN is connected, macOS uses that VPN's proxy settings, so the
  system proxy set here has no effect.
- A previous system proxy that had a password comes back without the password.

**Windows**
- `wintun.dll` and `libcronet.dll` are bundled next to the cores.
- VPN mode shows the UAC prompt on each connect, unless the app runs as
  administrator.

**Linux**
- `setup` needs `unzip`, like Flutter itself.
- VPN mode uses `pkexec` (package `polkit` or `policykit-1`), once per connect.
  Without prompts: `sudo setcap cap_net_admin,cap_net_raw+ep <bundle>/cores/xray`
  and the same for `sing-box`, for example in a package's install script.
- An AppImage is mounted for its user only, so `pkexec` cannot read the cores in
  it (expected from how FUSE mounts work, not tried). Prefer deb, rpm or tar.
- The official sing-box needs glibc; it does not run on Alpine.
- VPN mode with Xray needs systemd-resolved; see above.

**Licences**: sing-box is GPL-3.0-or-later and Xray-core MPL-2.0. `setup` bundles
their licence files; the app's developer has to comply with them.

## Running the tests

`flutter test test/platform/desktop` with `V2RAY_BOX_CORES_DIR` set to a directory
with `xray` and `sing-box`. Two parts change the system and only run on request, in
a container: `V2RAY_BOX_TUN_TEST=1` (`--cap-add NET_ADMIN --device /dev/net/tun`,
`iproute2`, `sudo`, `curl`; `resolvectl` or a stand-in) and
`V2RAY_BOX_PROXY_TEST=1` (`gsettings` with `GSETTINGS_BACKEND=keyfile`,
`kwriteconfig5` or `6`).
