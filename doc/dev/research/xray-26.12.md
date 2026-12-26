# Xray-core / libXray research notes (v26.12.22), written 2026-12-26

Source-reading only. Nothing was built or run, so the sample config has **not** been passed through `xray -test`.

| Repo | Commit | Date |
|---|---|---|
| XTLS/Xray-core `v26.12.22` | `cb0b20ee851d7fd68a903756b0c6ae3cd6486349` | 2026-12-22 |
| XTLS/libXray `v26.12.22` | `6088b4e52f1e65f3e708c4db1ab9998d23fe2d2e` | 2026-12-23 |
| 2dust/v2rayNG (default branch) | `49a17b3da81381fd7e22a23617f71a6bb4988831` | 2026-12-25 |
| XTLS/Xray-docs-next | `143d64f8ac497e79405d9693ee6c51f50611d098` | 2026-12-21 |

Xray-docs-next was cloned but not used: every claim comes from code, commit subjects or release notes. Paths are relative to the named repo. `conf/` = `Xray-core/infra/conf/`.

## 1. libXray API

### 1.1 One entry point

`func Invoke(requestJSON string) string` (`invoke.go:26`). There is **no** per-function base64-JSON API any more: plain JSON string in, plain JSON string out. C export: `char* CGoInvoke(char*)` + `void CGoFree(char*)` (`cgo_bridge/main.go:17,23`).

```json
{"apiVersion":3,"method":"runXray","payload":{"xrayJson":"{\"outbounds\":[]}"}}
{"success":true,"data":{},"error":""}
```

- `apiVersion` must be exactly 3 (`invoke_model.go:10`, `invoke.go:75`). Envelope structs: `invoke.go:15`, `invoke_model.go:29`. Request and response are limited to 16 MiB (`invoke.go:22`). README: no API stability guarantee.
- `xrayJson` is JSON **text**. libXray reads no config file paths; to run from a file, read it yourself. A top-level request `env` is ignored; use the Xray config's root `env` (README.md `## API`, line 184).

Methods (`invoke_model.go`, dispatch in `invoke.go`):

| method | payload | data |
|---|---|---|
| `runXray` | `{xrayJson}` | `{}` |
| `stopXray` | none | `{}` |
| `getXrayState` | none | `{running}` |
| `xrayVersion` | none | `{version}` |
| `testXray` | `{xrayJson}` | `{}` |
| `pingBatch` | `{configs:[{xrayJson,outboundTag?}],timeout,url,warm?}` | `{results:[{success,delay,error?}]}` |
| `convertShareLinksToXrayJson` | `{text,age?:{secretKey}}` | `{outbounds:[...]}` |
| `convertXrayJsonToShareLinks` | `{xrayJson}` | `{links}` |
| `decodeSubscriptionText` | `{text,age?}` | `{text}` (age decryption only, no base64 decode) |
| `generateAgeKeyPair` | `{keyType?: "x25519"|"hybrid"}` | `{secretKey,publicKey}` |
| `getFreePorts` | `{count,excludePorts?}` | `{ports:[int]}` |
| `countGeoData` | `{name,geoType:"domain"|"ip",datDir}` | `{}`; writes `<datDir>/<name>.json` |
| `resetConnections` | `{keepLocalAddrs?:[ip]}` | `{closed,kept,canceled}` |
| `getWindowsVpnUplink` | none | `{fingerprint}` (Windows only) |

Behaviour:
- `runXray` fails with "xray is already running" if an instance exists (`xray/xray.go:63`). Stop/state/version: `xray/xray.go:88,95,109`.
- `testXray` = load + `core.New` + close, no `Start` (`xray/validation.go:10`). `testXray` and `pingBatch` **fail while an instance is running** in the same process (`xray/validation.go`, `xray/ping_batch.go:66`).
- `pingBatch`: at most 5 configs (`ping_batch.go:26`), only `outbounds` is read, target = `outboundTag`, else tag `proxy`, else first; follows `sockopt.dialerProxy`. HTTP HEAD; `delay` 10000 = error, 11000 = timeout (`nodep/measure.go:11`). `timeout` is in seconds. There is no single-config ping and no ping of the running instance through libXray (do HTTP through the local SOCKS/HTTP inbound yourself).
- `getFreePorts`: TCP only, not reserved (`nodep/port.go`).
- `resetConnections` needs root `env` `"libxray.conntrack":"true"` before the first `runXray` (`xray/conntrack.go:21,44,70`). With it on, later `RegisterDialerController` calls return errors, so on Android register controllers first (README.md:284).
- **No stats query function and no `SetTunFd`** (README.md:232: SetTunFd removed). No geo download method in Invoke (`download_geo/` is a build helper).
- Geo asset directory: put `"env":{"xray.location.asset":"/path"}` in the config (`common/platform/platform.go:13`, env applied `conf/xray.go:590`).
- iOS build sets GC 10 %, memory limit 30 MB and frees memory every second (`memory/memory_ios.go:14,28`).

### 1.2 Android bindings (`android_wrapper.go`, `//go:build android`)

```go
type DialerController interface { ProtectFd(int) bool }                       // :13
func SetDNS(controller DialerController, server string) error                 // :19  server "8.8.8.8:53"
func ResetDNS()                                                               // :29
type ProcessFinder interface { FindProcessByConnection(network, srcIP string, srcPort int, destIP string, destPort int) int } // :35
type TunFlowAdmission interface { Admit(network, srcIP string, srcPort int, destIP string, destPort int) bool }               // :42
func SetTunFlowAdmission(admission TunFlowAdmission)                          // :51
func RegisterDialerController(controller DialerController)                    // :59
func RegisterListenerController(controller DialerController)                  // :65
func RegisterProcessFinder(finder ProcessFinder, sdkVersion int)              // :76
```

Go `int` becomes Java `long` (README Java examples). Java names `libXray.LibXray`, `libXray.DialerController` follow gomobile conventions — UNVERIFIED (not built). There is no unregister for the dialer/listener controllers (`controller/controller_android.go`): register once per process.

### 1.3 Running Xray from an Android VpnService

No fd API. Order:
1. `VpnService.Builder ... establish()`; keep the `ParcelFileDescriptor` open (addresses, routes, DNS, per-app rules are all set on the Builder; Xray configures nothing on Android).
2. `RegisterDialerController(protect)`, `RegisterListenerController(protect)` (or exclude your own package with `addDisallowedApplication`), then `SetDNS(protect, "8.8.8.8:53")`.
3. Put the fd in the config and add a `tun` inbound:
```json
{"env":{"xray.tun.fd":"57","xray.location.asset":"/data/data/app/files"},
 "inbounds":[{"tag":"tun-in","protocol":"tun","settings":{"mtu":1500},
              "sniffing":{"enabled":true,"destOverride":["http","tls","quic"]}}]}
```
4. `Invoke(runXray)`. Xray **duplicates** the fd and closes only its duplicate (`proxy/tun/tun_android.go:24`), so the app still closes the ParcelFileDescriptor after `stopXray`, otherwise the VPN stays up.
- A missing `xray.tun.fd` means fd `0` (`tun_android.go`, default "0").
- `autoOutboundsInterface:"auto"` is unsupported on Android; a real interface name is required if used (`tun_android.go:81`).
- DNS hijack: route `inboundTag:["tun-in"], port:53` to a `dns` outbound.
- External tun2socks into the SOCKS inbound remains possible but is no longer needed.

### 1.4 iOS / macOS NetworkExtension

libXray has no fd helper. Find the utun fd yourself and pass it as `xray.tun.fd` in root `env`; use the same `tun` inbound. Snippet from `proxy/tun/README.md:346` (## iOS SUPPORT):

```swift
var buf = [CChar](repeating: 0, count: Int(IFNAMSIZ))
let tunFd = (0...1024).first { fd in
    var len = socklen_t(buf.count)
    return getsockopt(fd, 2 /*SYSPROTO_CONTROL*/, 2 /*UTUN_OPT_IFNAME*/, &buf, &len) == 0
        && String(cString: buf).hasPrefix("utun")
}
```
With the fd set, Darwin `NewTun` dups it and does not own the original (`proxy/tun/tun_darwin.go:147,173`). Without it (macOS CLI) Xray creates its own utun. Addresses/routes/DNS come from `NEPacketTunnelNetworkSettings`. Watch the extension memory limit.

### 1.5 Desktop core shipped by libXray

`build/main.py windows|linux` also produces `bin/xray(.exe)` from `desktop_bin/`: `xray run -config <file> [-set-dns=true|false] [-dns IP:port] [-error-file path]` (`desktop_bin/command.go`). `-dns` is mandatory unless `-set-dns=false`; config must be a **file** (no stdin, `desktop_bin/main.go`); stops on SIGINT/SIGTERM. This is not the official Xray CLI.

### 1.6 Build

- `go.mod:3` `go 1.27.5`; Xray-core `v1.260327.1-0.20261222153708-cb0b20ee851d` (`go.mod:9`, `build/app/build.py:13`). Go import tag mirrors CalVer as SemVer (`v1.YYMMDD.0`, README).
- gomobile: `latest` unless `LIBXRAY_GOMOBILE_VERSION` is set (`build/app/build.py:128`); go.mod records `golang.org/x/mobile v0.0.0-20261210021432-8278c22f72ca`.
- Android: `python3 build/main.py android [local] [--no-snapshot]` with `ANDROID_NDK_HOME`. Runs `gomobile bind -target android -androidapi 21 -trimpath -ldflags="-checklinkname=0 -s -w -buildid= -extldflags=-Wl,-z,max-page-size=16384"` (`build/app/android.py:12-30`). **16 KB pages are handled.** `LIBXRAY_ANDROID_API` raises minSdk. Outputs `libXray.aar`, `libXray-sources.jar`. CI uses NDK `r30` (`.github/workflows/build.yml:14`).
- Apple (cgo, what CI publishes): `python3 build/main.py apple go` → `LibXray.xcframework` (static `c-archive` + module map, Swift `import LibXray`, call `CGoInvoke`). iOS 15.0, macOS 12.0, tvOS 17.0 (`build/app/apple_go.py:44-75`). No Mac Catalyst.
- Apple (gomobile): `python3 build/main.py apple gomobile` → `-target ios,iossimulator,macos,maccatalyst -iosversion 15.0` (`build/app/apple_gomobile.py:24`). No tvOS, no macOS min version.
- Windows/Linux: `python3 build/main.py windows|linux` → `windows_dll/libXray.dll` (MinGW gcc; LLVM-MinGW on arm64) or `linux_so/libXray.so`, plus `bin/xray`.
- **Only one Go runtime per process** (README.md:126): libXray cannot be linked into the same process as another Go library (e.g. sing-box `libbox`).
- libXray releases are marked prerelease and ship zipped CI artifacts (`build.yml`).

## 2. TUN inbound

Config `conf/tun.go:17`:

| key | type | notes |
|---|---|---|
| `name` | string | default random `utun10..1024` |
| `desc` | string | Windows Wintun tunnel type, default `Wintun` |
| `guid` | string | Windows only, canonical GUID |
| `mtu` | uint | default 1500 |
| `gateway` | [CIDR] | interface addresses |
| `dns` | [ip] | applied to adapter on Windows only |
| `userLevel` | uint | |
| `autoSystemRoutingTable` | [CIDR] | routes to add |
| `autoOutboundsInterface` | string | `"auto"` or interface name; defaults to `auto` when routes are set (`tun.go:75`) |
| `autoSystemDnsToGateway` | bool | Linux (systemd-resolved) / FreeBSD (resolvconf) |
| `autoSystemWfpBlockLeak` | [string] | Windows: `dns`, `misconfigtun`, `all`, `allexceptlan`, `tcp/…`, `udp/…`, `icmp`, `CIDR:` prefix |

No `port`/`listen` needed. Traffic counters and `sniffing` work on it.

| OS | fd | auto routes | auto DNS |
|---|---|---|---|
| Android | `xray.tun.fd` | no (VpnService) | no |
| iOS | `xray.tun.fd` | no (NE settings) | no |
| Windows | creates Wintun; `wintun.dll` next to exe | yes | yes (`dns`; WFP leak block) |
| Linux | creates, or `xray.tun.fd` | yes | only `autoSystemDnsToGateway`, needs systemd-resolved ≥240 |
| macOS | creates utun, or fd | yes | **no** |

Limitations (`proxy/tun/README.md` ## LIMITATION, line 119): only ICMP echo, answered locally; every TCP SYN is accepted even for dead hosts. Stack is Xray's own since gVisor was replaced (#7130). Elevated privileges needed on desktop (README "start as administrator"; Linux capability requirement UNVERIFIED). Go hook `SetFlowAdmission` for per-flow allow/deny (`proxy/tun/handler.go:49`).

## 3. Breaking changes and new features

"Since" is the first release after the commit date (commit list `compare/v26.3.27...v26.12.22`); older items from release notes.

### 3.1 Hard breaks for old client configs

| Old | Now | Since | Source |
|---|---|---|---|
| `tlsSettings.allowInsecure: true` | error; use `pinnedPeerCertSha256` (hex, comma list) / `verifyPeerCertByName` | removed v26.2.6, auto-disabled 2026-06-01 | `conf/transport_security.go:363` |
| `settings.vnext` / `settings.servers` in any proxy outbound | error; flat `settings.address/port/...` | v26.12.22 (#7505) | `conf/vless.go:243`, `socks.go:83`, `trojan.go:34`, `shadowsocks.go:194`, `http.go:66`, `vmess.go:121` |
| outbound `"mux":{...}` | **silently ignored** (warning); use `settings.multiplex` on VLESS/VMess only | v26.12.22 (#7364) | `conf/xray.go` OutboundDetourConfig `LegacyMux`; `vless.go:198` |
| `concurrency`, `xudpConcurrency` | `maxInnerConns`, `xudpMaxInnerConns`, plus `maxReuseTimes`, `xudpMaxReuseTimes`; `xudpProxyUDP443` default `reject` | v26.12.22 (#4231) | `conf/vless.go:198-240` |
| outbound `proxySettings` | error; `streamSettings.sockopt.dialerProxy` | version UNVERIFIED | `conf/xray.go:305` |
| VLESS (no encryption) or Trojan without TLS/REALITY to a public address | build error | v26.7.11 (#6303) | `conf/xray.go:203-245` |
| VMess `security: none/zero`, SS `method: none/plain` | removed (VMess falls back to `auto`; SS errors) | v26.7.11 (#6303) | `conf/vmess.go:27`, `shadowsocks.go:16` |
| network `h2`/`h3`/`http`, `quic` | error → XHTTP | before 2025-06 (exact version UNVERIFIED) | `conf/transport_internet.go:35,37` |
| `security:"xtls"` | error | old | `conf/transport_internet.go:131` |
| domain-socket transport (`ds`) | not in the network list (unix-path `listen` still works) | old | `conf/transport_internet.go:18-48` |
| mKCP `header`, `seed` | parsed but not used by `Build()`; use `finalmask.udp` `mkcp-legacy` | v26.x (#6201) | `conf/transport_method.go:537-586` |
| `echForceQuery` | removed; configured ECH is always forced | v26.5.3 (#6032) | release commits |
| XHTTP `sessionPlacement`/`sessionKey` | `sessionIDPlacement`/`sessionIDKey` + `sessionIDTable`, `sessionIDLength` | v26.6.22 (#6258) | `conf/transport_method.go:266` |
| Freedom `finalRules` | `firewall` (old name still read, warns); `blockDelay` → `delay` | v26.12.22 | `conf/freedom.go:217` |
| Freedom `fragment`, `noises`, `proxyProtocol`, `domainStrategy` | deprecated → `finalmask.tcp fragment`, `finalmask.udp noise`, `finalmask.tcp proxy-protocol`, `sockopt.domainStrategy` | | `conf/freedom.go:122,179`; `xray.go:~413` |
| `blackhole` outbound | deprecated (still works) → freedom with `firewall:[{"action":"block"}]` (note block applies a delay by default) | v26.12.22 | `conf/blackhole.go:23` |
| DNS outbound `nonIPQuery`, `blockTypes`, action `reject` | `rules:[{action: direct|drop|return|hijack, qType, domain, rCode}]` | v26.6.22 / later | `conf/dns_proxy.go:24,69` |
| `legacy reverse`, global `transport` | error | | `conf/xray.go` |
| WireGuard outbound `domainStrategy`, `remoteDNS:"local"` | removed; `remoteDNS` must be IPs | v26.9.30 (#6771) | `conf/wireguard.go:60` |

Multiplex (`proxy/vless/account.go:77-96`): `settings.multiplex` is off unless `maxInnerConns` or `xudpMaxInnerConns` > 0 (both 0 = no mux, including no XUDP mux); negatives are errors; `maxReuseTimes`/`xudpMaxReuseTimes` 0 = 1024; `xudpProxyUDP443` = `reject|allow|skip`. Example `{"multiplex":{"maxInnerConns":8,"xudpMaxInnerConns":16}}` (values are illustrative).

Still deprecated-but-working (warnings): VMess, Trojan, Shadowsocks, gRPC, WebSocket, HTTPUpgrade (`conf/transport_internet.go:27-33`).

### 3.2 Behaviour changes
- Default uTLS fingerprint `""` = Chrome auto; `hellochrome_155` is the new default (#7135, v26.11.9). `tls.go:249,265`. REALITY rejects `unsafe`/`hellogolang`.
- TLS uses Xray's **built-in root CAs** by default; `useSystemCA` to opt out (#7105, v26.10.21; `transport/internet/tls/config_other.go:17`).
- XHTTP client default `xmux.maxConnections` 3 (6 briefly) (`conf/transport_method.go:466`).
- REALITY server `minClientVer`: a commit (af7eb68) made 26.3.27 the default, but the assignment is **commented out** at this tag (`conf/transport_security.go`, REALITYConfig.Build), so there is no default now. Server operators may still set it.
- `pinnedPeerCertSha256` pinning a CA needs `serverName`/`verifyPeerCertByName`/address (#6472, commit title; see `transport/internet/tls/config.go:331-352`).
- MPTCP off by default for listeners (v26.10.31, `transport/internet/system_listener.go:156-177`). FakeDNS IPv6 pool default `2001:2::/48` (`app/dns/types/fakedns.go:14`).
- Freedom has a default private-address block only for server-type inbounds (vless, vmess, trojan, hysteria, wireguard, masque, shadowsocks); not for socks/http/tun (`proxy/freedom/freedom.go:193`).

### 3.3 Transports (`streamSettings.method`, `network` still accepted as old name)
`raw|tcp`, `xhttp|splithttp`, `kcp|mkcp`, `grpc`, `ws|websocket`, `httpupgrade`, `hysteria`, `masque`, `xdrive` (`conf/transport_internet.go:18-48`). `method` overrides `network`. Settings keys: `rawSettings|tcpSettings, xhttpSettings, kcpSettings, grpcSettings, wsSettings, httpupgradeSettings, hysteriaSettings, masqueSettings, xdriveSettings, sockopt, finalmask`; stream may also carry `address`/`port`. REALITY only with raw, xhttp, grpc.

- **xhttp** (`transport_method.go:266`): `host, path, mode (auto|packet-up|stream-up|stream-one), headers (no Host), xPaddingBytes, xPaddingObfsMode/Key/Header/Placement/Method, uplinkHTTPMethod, sessionIDPlacement/Key/Table/Length, seqPlacement/Key, uplinkDataPlacement/Key, uplinkChunkSize, noGRPCHeader, noSSEHeader, scMaxEachPostBytes, scMinPostsIntervalMs, scMaxBufferedPosts, scStreamUpServerSecs, serverMaxHeaderBytes, xmux{maxConcurrency,maxConnections,cMaxReuseTimes,hMaxRequestTimes,hMaxReusableSecs,hKeepAlivePeriod}, downloadSettings (a full stream object), h2Params, extra`. If `extra` exists it **replaces** all other fields except `host/path/mode` (`:317` onward).
- **raw**: `header` (none/http), `acceptProxyProtocol` (`:241`). **ws** `host,path,headers,heartbeatPeriod` (`:623`). **httpupgrade** `host,path,headers` (`:665`). **grpc** `authority,serviceName,multiMode,idle_timeout,health_check_timeout,permit_without_stream,initial_windows_size,user_agent` (`:588`). **kcp** `mtu,tti,uplinkCapacity,downlinkCapacity,cwndMultiplier,maxSendingWindow` (`:537`).

### 3.4 Outbound protocols
`freedom|direct, blackhole|block, loopback, dns, http, socks, shadowsocks (incl. 2022), vmess, vless, trojan, wireguard, hysteria, masque` (`conf/xray.go:44-60`). **No TUIC.** Inbounds add `mixed, tunnel|dokodemo-door, tun`.

- **Hysteria2** = `protocol:"hysteria"`, `settings:{version:2,address,port}` (`conf/hysteria.go:13`), `streamSettings:{method:"hysteria",security:"tls",hysteriaSettings:{version:2,auth,udpIdleTimeout 2..600}}` (`transport_method.go:767`). Obfs/hopping/bandwidth live in `finalmask`:
```json
"finalmask":{"udp":[{"type":"salamander","settings":{"password":"pw"}},
  {"type":"udphop","settings":{"mode":"intervalLocal,intervalRemote","interval":30,"remotePorts":"20000-30000"}}],
  "quicParams":{"congestion":"brutal","brutalUp":"50 mbps","brutalDown":"100 mbps"}}
```
(shape from libXray `share/hysteria2.go:77-190`; `udphop` must come after salamander. Exact bandwidth string syntax: UNVERIFIED.)
- **MASQUE** (CONNECT-IP, incl. WARP): outbound `settings:{address,port,remoteDNS}`, `masqueSettings{host,path,user,pass,headers,warp{privateKey,publicKey,address},xmux}` (`conf/masque.go`, `transport_method.go:809`). v26.10.21.
- **XDRIVE** transport (storage-backed), VLESS+Encryption+multiplex only (`conf/xray.go` validateXDrive).
- **WireGuard** (`conf/wireguard.go:18,60`): `secretKey,address,peers[{publicKey,preSharedKey,endpoint,keepAlive,allowedIPs}],mtu (1420),reserved,noKernelTun,remoteDNS`.

### 3.5 VLESS
- Flat settings: `address,port,id,flow,encryption,level,email,multiplex,reverse,testpre,testseed` (`conf/vless.go:223`).
- `flow`: `""`, `xtls-rprx-vision`, `xtls-rprx-vision-udp443` (`vless.go:256`).
- `encryption` is **required**: `"none"` or `mlkem768x25519plus.<native|xorpub|random>.<1rtt|0rtt>[.padding…].<base64url key 32 or 1184 bytes>…` (`vless.go:324` onward). Generate with `xray vlessenc`.

### 3.6 TLS (`conf/transport_security.go:300`)
`serverName, alpn, fingerprint, certificates, minVersion, maxVersion, cipherSuites, curvePreferences, enableSessionResumption, disableSystemRoot, useSystemCA, rejectUnknownSni, masterKeyLog, pinnedPeerCertSha256, verifyPeerCertByName, echConfigList, echServerKeys, echSockopt`. `allowInsecure` still parsed, errors when true. Pins are SHA-256 hex, colons allowed.

### 3.7 REALITY client (`conf/transport_security.go:27`)
`serverName, fingerprint, password` (alias `publicKey`, 32 bytes base64url), `shortId` (≤16 hex), `mldsa65Verify` (1952 bytes base64url), `spiderX` (starts `/`, default `/`), `show, masterKeyLog`. Client must not send `serverNames`/`shortIds`.

### 3.8 finalmask (`conf/transport_finalmask.go:84-105,1435,1540`)
`{"tcp":[{type,settings}],"udp":[...],"quicParams":{...}}`
- tcp: `filter, header-custom, proxy-protocol, fragment, sudoku, xmc`
- udp: `filter, header-custom, mkcp-legacy, noise, salamander, sudoku, xdns, xicmp, realm, udphop, turn`
- fragment: `packets ("tlshello" or range), length, delay, lengths[], delays[], maxSplit` (`:295`)
- noise: `reset, noise:[{type,packet,rand,randRange,delay}], script` (`:364`)
- quicParams: `congestion ("",reno,bbr,brutal,force-brutal), bbrProfile, brutalUp, brutalDown, brutalDisableLossCompensation, init/max Stream/Connection ReceiveWindow, maxIdleTimeout (4..120), keepAlivePeriod, disablePathMTUDiscovery, disableChromeParrot, disableGSO, maxIncomingStreams, disableStatelessReset, debug`
- `udpHop` moved out of quicParams into a `udphop` mask (#6327, v26.9.30).
- XMC had breaking wire changes (v26.12.22).

### 3.9 sockopt (`conf/transport_sockopt.go:21,45`)
`mark, tcpFastOpen, tproxy, acceptProxyProtocol, domainStrategy (AsIs|UseIP[v4|v6|v4v6|v6v4]|ForceIP…), dialerProxy, tcpKeepAliveInterval, tcpKeepAliveIdle, tcpCongestion, tcpWindowClamp, tcpMaxSeg, penetrate, tcpUserTimeout, v6only, interface, tcpMptcp, customSockopt, addressPortStrategy, happyEyeballs{prioritizeIPv6,tryDelayMs (0=off),interleave (1),maxConcurrentTry (4)}, trustedXForwardedFor`. A failed `interface` bind now cancels the dial (#7173). Outbound also has `targetStrategy`.

### 3.10 DNS, routing, sniffing
- DNS top level (`conf/dns.go:164`): `servers, hosts, clientIp, tag, queryStrategy, disableCache, serveStale, serveExpiredTTL, disableFallback, disableFallbackIfMatch, enableParallelQuery, useSystemHosts, script`. Server object (`:19`): `address, port, domains, expectedIPs, unexpectedIPs, skipFallback, queryStrategy, tag, timeoutMs, finalQuery, clientIp, …`. Address schemes: `https://, h2c://, https+local://, quic+local://, tcp://, tcp+local://, udp://, udp+local://, localhost, fakedns` (`app/dns/nameserver.go`).
- Routing (`conf/router.go:71,142`): `domainStrategy, balancers, rules, script`; rule keys `domain|domains, ip, port, network, sourceIP|source, sourcePort, user, vlessRoute, inboundTag, protocol, attrs, localIP, localPort, process, localOS, webhook, outboundTag, balancerTag, ruleTag`. `process` matches UID on Android (v26.4.13), works on macOS not iOS. Removed: `domainMatcher` (v25.9.5), `UseIP` option (v25.12.8).
- Sniffing (`conf/xray.go:~62`): `enabled, destOverride (http|tls|quic|fakedns), domainsExcluded, ipsExcluded, metadataOnly, routeOnly`. `fakedns+others` removed as option v25.6.8 (still accepted as alias of fakedns).
- Other top-level keys: `env, log, api, metrics, stats, policy, fakeDns, observatory, burstObservatory, version, geodata` (`conf/xray.go:448`). `geodata{cron,outbound,assets[{url,file}]}` auto-updates dat files (`conf/geodata.go:48`).

## 4. Stats

Required in all cases:
```json
"stats":{},
"policy":{"system":{"statsInboundUplink":true,"statsInboundDownlink":true,
                    "statsOutboundUplink":true,"statsOutboundDownlink":true}}
```
(`conf/policy.go:56`). Counter names `inbound|outbound|user>>>X>>>traffic>>>uplink|downlink` (`app/proxyman/inbound/always.go:26`, `outbound/handler.go:34`, `app/dispatcher/default.go:147`).

**A. metrics (simplest; recommended).** `"metrics":{"listen":"127.0.0.1:49227"}` (`conf/metrics.go:8`, tag defaults `Metrics`). `GET /debug/vars` (`app/metrics/metrics.go:137,175`):
```json
{"stats":{"inbound":{"socks-in":{"uplink":1,"downlink":2}},"outbound":{"proxy":{"uplink":1,"downlink":2}},"user":{}},
 "observatory":{}, "cmdline":[], "memstats":{}}
```
Values are cumulative since start; compute speed by difference. The same port serves `/debug/pprof/*` unauthenticated: on Android any app can reach loopback ports.

**B. gRPC.** `"api":{"tag":"api","listen":"127.0.0.1:8080","services":["StatsService"]}` (tag required, `conf/api.go:24,36`). `xray api statsquery --server=127.0.0.1:8080 [-pattern outbound] [-reset]` (`main/commands/all/api/stats_query.go:10,38`).

**libXray has no stats helper** at this version (README.md:662: query `/debug/vars` with an HTTP client; libXray samples nothing).

## 5. CLI

- `xray run -c stdin:` works: `conf` loader reads stdin (`main/confloader/external.go:31`), format `auto` maps `stdin:` to JSON (`core/config.go:115`). With no config file found, `run` falls back to `stdin:` (`main/run.go:206`). Verified by source only.
- **`xray run -c <file>` rejects regular files whose extension is not `.json .jsonc .yml .yaml .toml .pb .protobuf`** (`main/confloader/external.go`, readConfigFile). Temp config files must end in `.json`.
- `xray run -test -c file` exists (`main/run.go:58`); also `-dump`, `-confdir`, `-format`.
- Assets (`gh api repos/XTLS/Xray-core/releases/tags/v26.12.22`): `Xray-windows-64.zip`, `Xray-windows-arm64-v8a.zip`, `Xray-linux-64.zip`, `Xray-linux-arm64-v8a.zip`, `Xray-macos-64.zip`, `Xray-macos-arm64-v8a.zip`, `Xray-android-amd64.zip`, `Xray-android-arm64-v8a.zip` (no 32-bit Android). Also `windows-32`, `win7-*`, other arches.
- Every zip has a `.zip.dgst` with MD5, SHA1, SHA256, SHA512 (`.github/workflows/release.yml:223`).
- Zip contents: binary, `geoip.dat`, `geosite.dat`, `README.md`, `LICENSE`; Windows also `wintun.dll` + `LICENSE-Wintun` and files from `.github/build/windows/` (`release.yml:32,184-196`).

## 6. Share links

No formal spec except XTLS discussion #716 (cited by `libXray/share/parse_share.go`; discussion itself not fetched). Parsers: v2rayNG `V2rayNG/app/src/main/java/com/v2ray/ang/fmt/`, libXray `share/`. Query values percent-encoded; `#fragment` = name (libXray stores it in outbound `tag`).

### 6.1 Common query parameters
(v2rayNG `fmt/FmtBase.kt:57`; libXray `share/stream.go:28`, `share/transport_build.go:30`)

| param | meaning | Xray field | notes |
|---|---|---|---|
| `type` | transport | `streamSettings.network/method` | default tcp/raw; `gun`=grpc, `splithttp`=xhttp |
| `security` | `none/tls/reality` | `streamSettings.security` | libXray default none; trojan/hy2 default tls |
| `sni` | SNI | `serverName` | libXray: defaults to host for vless/vmess |
| `fp` | uTLS fingerprint | `fingerprint` | |
| `alpn` | comma list | `tlsSettings.alpn` | |
| `ech` | ECH config list | `echConfigList` | |
| `pcs` | cert SHA-256 pins | `pinnedPeerCertSha256` | |
| `vcn` | verify cert by names | `verifyPeerCertByName` | |
| `insecure`,`allowInsecure`,`allow_insecure` | skip verify | **none (removed)** | v2rayNG still reads/writes; libXray ignores (rejects for hy2) |
| `pbk` | REALITY public key | `password`/`publicKey` | |
| `sid` | short id | `shortId` | |
| `spx` | spiderX | `spiderX` | |
| `pqv` | ML-DSA-65 verify | `mldsa65Verify` | |
| `flow` | VLESS flow | `settings.flow` | |
| `encryption` | VLESS enc / VMess cipher | `settings.encryption` / `settings.security` | |
| `host` | HTTP host | ws/httpupgrade/xhttp `host`; raw http header | comma list for raw |
| `path` | path | `path` | |
| `headerType` | raw `http` header | `rawSettings.header.type` | kcp headerType obsolete |
| `seed` | kcp seed | obsolete | v2rayNG only; libXray drops |
| `mtu`,`tti` | kcp | `kcpSettings` | |
| `serviceName`,`authority` | grpc | `grpcSettings` | |
| `mode` | grpc `gun/multi`; xhttp mode | `multiMode` / `xhttpSettings.mode` | libXray rejects `guna` |
| `extra` | xhttp extra JSON | `xhttpSettings.extra` | |
| `fm` | finalmask JSON | `streamSettings.finalmask` | wireguard also accepts `finalmask`,`finalMask` in v2rayNG |
| `quicSecurity`,`key` | QUIC | dead | |

### 6.2 Per protocol
- **vless** `vless://uuid@host:port?…#name`. v2rayNG rejects a link with no query (`fmt/VlessFmt.kt:17`).
- **vmess**, two forms: (a) legacy v2 `vmess://base64(JSON)` fields `v,ps,add,port,id,aid,scy,net,type,host,path,tls,sni,alpn,fp,insecure,vcn,pcs` (`dto/VmessQRCode.kt`; `fmt/VmessFmt.kt:24`): for grpc `type`=mode, `path`=serviceName, `host`=authority; for kcp `path`=seed. (b) URI form like vless (`VmessFmt.kt:160`). **libXray supports only (b); base64 JSON is not supported** (README.md:432; `share/parse_share.go:155`). The plugin must parse it itself.
- **trojan** `trojan://password@host:port?…`; default security tls (`fmt/TrojanFmt.kt:18`; `parse_share.go:274`).
- **shadowsocks** SIP002 `ss://base64url(method:password)@host:port/?plugin=…#name`; plain percent-encoded `method:password` for 2022 methods (`parse_share.go:129`; `fmt/ShadowsocksFmt.kt:30`). Methods: `2022-blake3-aes-128-gcm`, `-aes-256-gcm`, `-chacha20-poly1305`, `aes-128-gcm`, `aes-256-gcm`, `chacha20-ietf-poly1305`, `xchacha20-ietf-poly1305` (`conf/shadowsocks.go:16`, `proxy/shadowsocks_2022/shadowsocks_2022.go:186`). Legacy fully-base64 form: v2rayNG only (`ShadowsocksFmt.kt:78`). `plugin`: v2rayNG maps only `obfs=http` (`obfs-host`, `path`) to raw http header; Xray has no SIP003 plugin field; libXray's SS parser does not read `plugin`.
- **hysteria2 / hy2** `hysteria2://auth@host:port[,ports]?…`; default port 443.
  - `sni`, `obfs=salamander`, `obfs-password` (≥4 chars in libXray): both.
  - `mport` (port hopping): v2rayNG; libXray also accepts multi-port authority and `ports`; `hop-interval` (≥5, default 30), `up`, `down`: libXray (`share/hysteria2.go:94-175`).
  - `pinSHA256`: v2rayNG maps to `pcs`; **libXray rejects the link**. `insecure=1`: libXray rejects.
  - `minPacketSize`, `maxPacketSize` (with `obfs=gecko`, → salamander `packetSize`): v2rayNG only.
- **tuic**: **not supported** by Xray-core (no outbound, `conf/xray.go:44`), libXray (`parse_share.go:45`) or v2rayNG (commented out, `enums/EConfigType.kt:14`). Parameter list therefore not documented here.
- **wireguard** (v2rayNG only, `fmt/WireguardFmt.kt:19`): `wireguard://secretKey@host:port?publickey=&address=&presharedkey=&reserved=&mtu=&dns=&fm=`. → `secretKey`, peer `publicKey/preSharedKey/endpoint`, `address`, `reserved` (3 bytes), `mtu`, `remoteDNS`. Also imports wg-quick `.conf` (`:48`).
- **socks** `socks://base64(user:pass)@host:port` (both; `fmt/SocksFmt.kt:18`, `parse_share.go:~230`).
- **http** proxy links: libXray does not parse `http://` as a proxy share link, and v2rayNG has an `HTTP` profile type (`enums/EConfigType.kt:17`) but no HTTP link parser in `fmt/` (libXray schemes: `parse_share.go:45`). No convention to follow.
- **masque** (v2rayNG only, `fmt/MasqueFmt.kt:13`): `masque://privateKey@host:port?publickey=&address=&dns=&headers=&alpn=h3|h2&sni=…`.

libXray parser scheme list: `vless, vmess, socks, ss, trojan, hysteria2, hy2` (`parse_share.go:45`). Export skips unsupported outbounds. Conversion returns only `outbounds`, drops invalid ones silently.

## Complete minimal client config (v26.12.22)

Keys checked against `infra/conf` JSON tags; **not run**. Replace placeholders (a placeholder public key fails validation). `geoip.dat`/`geosite.dat` must be in the asset dir.

```json
{
  "log": {"logLevel": "warning"},
  "inbounds": [
    {"tag": "socks-in", "listen": "127.0.0.1", "port": 10808, "protocol": "socks",
     "settings": {"auth": "noauth", "udp": true},
     "sniffing": {"enabled": true, "destOverride": ["http", "tls", "quic"], "routeOnly": true}},
    {"tag": "http-in", "listen": "127.0.0.1", "port": 10809, "protocol": "http",
     "sniffing": {"enabled": true, "destOverride": ["http", "tls"], "routeOnly": true}}
  ],
  "outbounds": [
    {"tag": "proxy", "protocol": "vless",
     "settings": {"address": "server.example.com", "port": 443,
                  "id": "00000000-0000-0000-0000-000000000000", "encryption": "none"},
     "streamSettings": {
       "method": "xhttp", "security": "reality",
       "xhttpSettings": {"path": "/x", "mode": "auto"},
       "realitySettings": {"serverName": "www.example.com", "fingerprint": "chrome",
                           "password": "<x25519 public key, base64url>", "shortId": "0123456789abcdef", "spiderX": "/"}
     }},
    {"tag": "direct", "protocol": "freedom", "streamSettings": {"sockopt": {"domainStrategy": "UseIP"}}}
  ],
  "dns": {
    "tag": "dns-module",
    "queryStrategy": "UseIP",
    "servers": [
      {"address": "https://1.1.1.1/dns-query"},
      {"address": "localhost", "domains": ["full:server.example.com"], "skipFallback": true}
    ]
  },
  "routing": {
    "domainStrategy": "IPIfNonMatch",
    "rules": [
      {"inboundTag": ["dns-module"], "outboundTag": "proxy"},
      {"ip": ["geoip:private"], "outboundTag": "direct"},
      {"domain": ["geosite:private"], "outboundTag": "direct"}
    ]
  },
  "stats": {},
  "policy": {"system": {"statsInboundUplink": true, "statsInboundDownlink": true,
                        "statsOutboundUplink": true, "statsOutboundDownlink": true}},
  "metrics": {"listen": "127.0.0.1:49227"}
}
```

## Open / UNVERIFIED
- Nothing built or executed (stdin, `-test`, sample config, gomobile Java/ObjC symbol names).
- Exact version that removed `proxySettings`, HTTP and QUIC transports.
- XTLS discussion #716 text; tuic URI convention (no parser in the primary sources).
- Linux privilege requirements for TUN; `quicParams` bandwidth string syntax.
