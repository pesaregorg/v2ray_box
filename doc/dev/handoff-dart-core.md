# Hand-off: Dart core (branch `v2-dart-core`)

For the lead, and for the docs and example agents. Pinned cores: Xray-core
v26.12.22, sing-box v1.14.11.

## What exists

| Part | Where | How it was checked |
|---|---|---|
| `ProxyProfile`, share links | `lib/src/profile/**` | unit tests: round trips, malformed links, no credentials in errors |
| Import of sing-box / Xray JSON (also old `vnext` / `servers`) | `lib/src/profile/*_outbound_parser.dart`, `lib/src/subscription/profile_list_parser.dart` | unit tests, including builder output read back |
| `ConfigOptions` | `lib/src/config/config_options.dart`, `routing_options.dart` | unit tests |
| Xray and sing-box builders | `lib/src/config/**` | accepted by the real cores for every platform x mode x option set x group kind; traffic carried (below) |
| Android bridge | `config_builder.dart` | real sing-box plus real Xray, with a fixed-destination inbound instead of the TUN device |
| Subscriptions | `lib/src/subscription/subscription.dart` | unit tests against a local web server |
| Ping | `lib/src/ping/**` | end to end with spawned cores |
| Geo assets | `lib/src/geo/geo_assets.dart` | local web server; the default GitHub addresses only answered a HEAD request, the files were not downloaded |
| Clash API client, groups | `lib/src/groups/**` | end to end with real sing-box |
| `V2rayBox` facade | `lib/src/v2ray_box.dart` | fake platform, and real cores in proxy mode |

Not run anywhere: a real TUN device (needs root), native platforms, iOS.

### Running the tests

`flutter test` runs everything; the files in `test/cores/` need the binaries
(`V2RAY_BOX_CORES_DIR`, default `.cores/darwin-arm64` of the main checkout) and
are skipped with a message without them. `V2RAY_BOX_MATRIX_ONLY=<text>` limits
the matrix to matching rows, `V2RAY_BOX_MATRIX_REPORT=<file>` writes the table.

The matrix proves the path through the server: the client asks for `page.test`,
which does not exist, and only the server maps it to the local page.

## Protocol matrix

"T" = carried traffic; the letters name the server: X = Xray, S = sing-box.
Every T row was also accepted by `xray run -test` or `sing-box check`, without a
sing-box warning. "-" = `supports()` is false, with the reason given.

| Profile | Xray client | sing-box client |
|---|---|---|
| VLESS raw, no security (loopback) | T: X, S | T: X, S |
| VLESS raw TLS; + Vision | T: X | T: X |
| VLESS raw REALITY + Vision | T: X | T: X |
| VLESS raw REALITY + ML-DSA-65 | T: X | - cannot check the signature |
| VLESS encryption (ML-KEM-768), + mux | T: X | - Xray only |
| VLESS / VMess raw HTTP header | T: X | T: X |
| VLESS WS; WS TLS early data | T: X | T: X |
| VLESS WS TLS ECH | T: S | T: S |
| VLESS gRPC TLS; gRPC REALITY | T: X | T: X |
| VLESS HTTPUpgrade TLS | T: X | T: X |
| VLESS XHTTP plain, TLS + extra, REALITY | T: X | - no xhttp |
| VLESS / VMess mKCP, + seed and header | T: X | - no mKCP |
| VLESS HTTP/2 TLS; QUIC transport | - removed from Xray | T: S |
| TLS fragment on TLS; on REALITY | T: X, seen on the wire | T: X, seen on the wire; REALITY: the core has no fragment, left out |
| VMess raw | T: X, S | T: X, S |
| VMess WS TLS, gRPC TLS, HTTPUpgrade | T: X | T: X |
| VMess with sing-box multiplex | T: S (plain) | T: S |
| Trojan raw TLS | T: X, S | T: X, S |
| Trojan WS TLS, gRPC REALITY, plain on loopback | T: X | T: X |
| Shadowsocks AEAD and 2022 ciphers | T: X, S | T: X, S |
| Shadowsocks simple-obfs http | T: X | T: X |
| Shadowsocks over WS TLS | T: X | - no transport on Shadowsocks |
| Shadowsocks v2ray-plugin | - no plugins | T: X |
| Shadowsocks + ShadowTLS v3 | - no plugins | T: S |
| Hysteria2; + salamander and bandwidth | T: X, S | T: X, S |
| Hysteria2 gecko; port hopping (+ noise on Xray) | T: S | T: S |
| Hysteria 1 | - sing-box only | T: S |
| TUIC v5 | - sing-box only | T: S |
| AnyTLS | - sing-box only | T: S |
| Snell v4, v6 | - sing-box only | T: S |
| WireGuard | T: X, S | T: X, S, see note |
| SSH (key + host key) | - sing-box only | T: macOS `sshd` |
| SOCKS5 with password | T: X, S | T: X, S |
| SOCKS4a | - SOCKS5 only | T: S |
| HTTP proxy; HTTPS proxy | T: X; T: S | T: X; T: S |
| MASQUE h3, h2 | T: X | - Xray only |
| MASQUE WARP | validated only | - Xray only |
| Naive (https, quic) | - sing-box only | **not validated**: this binary has no `naive` |

Note: without a detour, sing-box's WireGuard did not complete a handshake with a
server on the same Mac, neither on loopback ("can't assign requested address")
nor on the LAN address (no error). The cause is not known; the loopback error
comes from the Darwin-only socket code of its wireguard-go, which iOS shares.
The row therefore runs through a `direct` detour, which uses an ordinary socket.
**Test sing-box WireGuard on iOS and macOS against a remote server.**

`test/cores/wire_test.dart` looks at the bytes for options that a core could
ignore without breaking traffic: fragment (first pieces of the ClientHello), mux
on both cores (number of connections), noise (first UDP packet).

Also carried traffic on both cores: chain through a SOCKS detour, auto-select
with a dead member, password on the local ports, server name resolved by the
direct DNS, tunnel DNS answered by the remote DNS through the proxy, fake DNS,
block and direct rules, raw JSON, stats endpoints. Xray only: load balancing,
region and ad presets from `.dat` files. sing-box only: selector switching. The
sing-box region and ad presets were tried once against the live rule sets.

`supports()` choices worth knowing:

- `insecure=1` without a pin is refused on Xray, which can no longer skip
  verification. The reason names the ways out.
- VLESS without encryption, and Trojan without TLS, to a public address are
  refused on Xray, because the core itself refuses to load them.
- sing-box is refused where it would silently drop a security check the link
  asks for (`pcs`, `vcn`, `pqv`).
- Naive reports sing-box support, although the official Android CLI build has
  no `naive`. Only the core knows; it says so when started.

## Contract changes and gaps for the lead

1. `ConfigOptions.systemProxy` cannot reach the desktop platform: neither
   `StartRequest` nor `PlatformSetup` has a field. Suggested:
   `LocalProxySpec.setSystemProxy` (bool). Until then the option does nothing.
2. With `proxyUsername` set, the desktop system proxy needs the credentials, or
   has to be refused. They are only inside the config today.
3. Xray on macOS in VPN mode does not set the system DNS (research notes,
   section 2). The desktop platform has to point it at `TunSpec.dnsServers`, or
   lookups to a router on the LAN bypass the tunnel.
4. New error code string `network` (`networkErrorCode`, exported) for failed
   downloads, because `V2rayBoxErrorCode` is frozen.
5. `lib/src/net/` and `lib/src/groups/` are new directories in the Dart core
   area.
6. Android additions (tunnel name `xray0`, `libxray.conntrack`) are applied and
   have builder tests. The auxiliary instance does not carry the flag.
7. About 90 members of the frozen models, the platform interface and the
   `*_options.dart` files have no dartdoc comment. The Dart core files have.
8. `test/cores/cores.dart` holds the default binary path the brief asked for,
   an absolute path in the owner's home. Consider `test/` in `.pubignore`.

## Known gaps

- sing-box refuses to start when a rule set has never been downloaded and the
  first server is unreachable. Once cached, it starts.
- Real-delay ping and the traffic tests ran in proxy mode only.
- `getOutboundGroups` is empty with Xray; its balancer picks by itself.
- Clash YAML subscriptions, wg-quick files and SSR links are not read.
- International domain names are passed on as written, not as punycode.
- Reading core JSON keeps the server, transport and security; client tuning
  such as `sockopt` or `multiplex` is dropped.
- `check` ran on macOS only. Xray validates some TUN keys per operating system,
  so the Windows and Linux TUN configurations still need their own first run.

## Breaking changes from 1.x

| 1.x | 2.0 |
|---|---|
| `VpnConfig`, `VpnConfig.fromLink` | `ProxyProfile`, `ProxyProfile.parse` / `tryParse` |
| `VpnConfig.isValidLink(link)` | `ProxyProfile.tryParse(link) != null` |
| `VpnConfig.ping`, `isSelected`, `id` | app state; keep it in the app |
| `parseConfigLink` returns `VpnConfig` | returns `ProxyProfile`, throws `FormatException`; deprecated |
| methods return `Future<bool>` | return `Future<void>` and throw `V2rayBoxException` |
| `connect(link, name:)` returns `bool` | throws on failure; has `engine:` |
| `restart(link, name:)` | `restart()` |
| `setCoreEngine(String)`, `getCoreEngine()` as `String` | `CoreEngine` |
| `getCoreInfo()` as `Map` | `CoreInfo` |
| `watchAlerts()`, `watchLogs()`, `watchPingResults()` as `Map` | `VpnAlert`, `LogEntry`, `PingResult` |
| `parseSubscription(link)` | `fetchSubscription(url)` or `Subscription.parse(body)` |
| `parseConfig(link)`, `formatConfig(json)` | `buildConfig([profile])`; `JsonEncoder.withIndent` |
| `generateConfig(link)` | `buildConfig([profile])`; deprecated |
| `availablePort()` | port 0 in `ConfigOptions` |
| `setNotificationTitle` / `StopButtonText` / `Icon` | `setNotificationOptions`; deprecated |
| `setDebugMode`, `getDebugMode` | `ConfigOptions.logLevel`; deprecated |
| `setPingTestUrl`, `getPingTestUrl` | `ConfigOptions.connectionTestUrl`; deprecated |
| `formatBytes` | `VpnStats.formatBytes`; deprecated |
| `getPlatformVersion`, `proxyDisplayType`, `setLocale`, `generateSubscriptionLink`, `setClashMode` | removed |

`ConfigOptions` fields (the saved JSON has a new shape, 1.x values are not read):

| 1.x | 2.0 |
|---|---|
| `blockAds`, `bypassLan` | `routing.blockAds`, `routing.bypassLan` |
| `logLevel` (String) | `LogLevel` |
| `ipv6Mode` (String) | `Ipv6Mode` |
| `remoteDnsAddress`, `directDnsAddress` | `dns.remote`, `dns.direct` (an IP address, no longer `local`) |
| `enableFakeDns` | `dns.fakeDns` |
| `mixedPort` | `socksPort`, and `httpPort` for Xray |
| `mtu` (9000), `strictRoute` | `tun.mtu` (1500), `tun.strictRoute` |
| `urlTestInterval` (seconds) | `connectionTestInterval` (`Duration`) |
| `allowConnectionFromLan` | `allowLan` |
| `setSystemProxy` | `systemProxy` |
| `resolveDestination`, `localDnsPort`, `enableClashApi`, `clashApiPort`, `enableTun`, `enableDnsRouting` | removed; automatic, or `setServiceMode` |

## New features

```dart
// Which core can run a server, and why not
final p = ProxyProfile.parse(link);
if (!p.supports(CoreEngine.xray)) print(p.unsupportedReason(CoreEngine.xray));

// Several servers: fastest, manual choice (sing-box), or spread (Xray)
await box.connectProfiles(profiles, group: OutboundGroupType.urlTest);
final groups = await box.getOutboundGroups();
await box.selectOutbound('proxy', groups.first.items.last.tag);

// Chain: reach `exit` through `entry`
await box.connectProfile(exit, detour: entry);

// Subscription with traffic, expiry and title
final sub = await box.fetchSubscription(url);
print('${sub.title}: ${sub.userInfo?.remaining} left');

// Routing presets and custom rules
await box.setConfigOptions(box.configOptions.copyWith(
  routing: const RoutingOptions(
    directRegion: 'ir',
    blockAds: true,
    rules: [RoutingRule(target: RouteTarget.block, domains: ['example.com'])],
  ),
));
await box.geoAssets.update(); // Xray only, for region, ads, geoip:, geosite:

// Anti-DPI, mux, fake DNS, LAN sharing with a password
const ConfigOptions(
  fragment: FragmentOptions(enabled: true, noise: true),
  mux: MuxOptions(enabled: true),
  dns: DnsOptions(fakeDns: true),
  allowLan: true, proxyUsername: 'u', proxyPassword: 'p',
);

// Delay tests, with results as they arrive
box.watchPingResults().listen((r) => print('${r.profile.name}: ${r.delay}'));
await box.pingAll(links);                      // through the proxy
await box.pingAll(links, mode: PingMode.tcp);  // connect time only
await box.pingConnected();                     // the running connection

// A complete core configuration; missing parts are added
await box.connectWithJson(json);
```
