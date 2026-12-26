# sing-box 1.14.11 research notes (researched 2026-12-26)

Sources (all cited paths are relative to the sing-box repo root unless prefixed):
- SagerNet/sing-box tag v1.14.11 = dd41fd809165ededc39f55d8017713cc7a223b30
- SagerNet/sing-box-for-android default branch = 72d9c4f495e0aa451b0ee17c7a54a6ceacb298d3 (prefix `android:`)
- SagerNet/sing-box-for-apple default branch = ea9f2f1a22d1e83978db6d4fd3110d48cc5c83bb (prefix `apple:`)
Nothing was built or executed. UNVERIFIED marks anything not confirmed from source.

## 1. Config migration: 1.11 client config -> 1.14.11 with no errors and no warnings

### 1.0 How deprecations behave (important)
`experimental/deprecated/stderr.go:31-45`: a deprecation whose scheduled removal is <= current minor+1 is
**fatal for the CLI** unless env `ENABLE_DEPRECATED_<NAME>=true`; others only warn. So in 1.14.11 the three
"1.12.0 -> 1.14.0" notes (`experimental/deprecated/constants.go:60-85` region) kill `sing-box run`:
`ENABLE_DEPRECATED_OUTBOUND_DNS_RULE_ITEM`, `..._MISSING_DOMAIN_RESOLVER`, `..._LEGACY_DOMAIN_STRATEGY_OPTIONS`.
The config decoder rejects unknown fields (`option/options.go:41`).

### 1.1 Table (old -> new)
| Area | Old | New | Deprecated / removed | 1.14.11 behaviour | Source |
|---|---|---|---|---|---|
| DNS server | `{"tag":"g","address":"tls://8.8.8.8"}` | `{"type":"tls","tag":"g","server":"8.8.8.8"}` | 1.12 / 1.14 | error | option/dns.go:32,120-147; docs/migration.md:258-765 |
| Per-server `client_subnet` | on server | DNS rule action `client_subnet`, or `dns.client_subnet` | 1.12 / 1.14 | error | docs/migration.md:720-765; option/dns.go:70 |
| DNS types | `local`, `tcp://`, `udp/IP`, `https://h/dns-query`, `quic://`, `h3://`, `dhcp://auto` | `type`: `local`,`tcp`,`udp`,`https`(+`path`),`quic`,`h3`,`dhcp`(+`interface`) | 1.12 / 1.14 | error | docs/migration.md:276-526 |
| DNS rcode server | `"address":"rcode://refused"` | DNS rule `{"action":"predefined","rcode":"REFUSED"}` | 1.12 / 1.14 | error | docs/migration.md:590-615 |
| address_resolver / address_strategy / strategy on server | `address_resolver` | `domain_resolver` on the server | 1.12 / 1.14 | error | docs/migration.md:622-650 |
| FakeIP | `dns.fakeip{enabled,inet4_range}` + `"address":"fakeip"` | server `{"type":"fakeip","tag":"fakeip","inet4_range":"198.18.0.0/15","inet6_range":"2001:2::/48"}` | 1.12 / 1.14 | error | option/dns.go:31,35-49; docs/configuration/dns/server/fakeip.md |
| DNS server `detour` to plain `direct` | `"detour":"direct"` (empty direct outbound) | omit `detour` | - | error "detour to an empty direct outbound makes no sense" | common/dialer/detour.go:68-74 |
| DNS rule `outbound` | `{"outbound":"any","server":"local"}` | `route.default_domain_resolver` or per-outbound `domain_resolver` | 1.12 / 1.14 | fatal (env override) | experimental/deprecated/constants.go (OptionOutboundDNSRuleItem); route/rule/rule_item_outbound.go:21 |
| Domain server address without resolver | (implicit) | `"route":{"default_domain_resolver":"local"}` or `"domain_resolver":{"server":"local","strategy":"prefer_ipv4"}` | 1.12 / 1.14 | fatal when >=2 DNS servers | common/dialer/dialer.go:104-133; option/outbound.go:104,114-121; option/route.go:18 |
| Dial `domain_strategy` | outbound `"domain_strategy":"prefer_ipv4"` | `"domain_resolver":{"server":"local","strategy":"prefer_ipv4"}` | 1.12 / 1.14 | fatal (env override) | common/dialer/dialer.go:85-91 |
| Inbound `sniff`, `sniff_override_destination`, `sniff_timeout` | inbound fields | route rule `{"action":"sniff","timeout":"300ms"}` (no override-destination equivalent documented) | 1.11 / 1.13 | error | option/inbound.go:53; protocol/tun/inbound.go:76; docs/migration.md:994-1047 |
| Inbound `domain_strategy` | inbound field | route rule `{"action":"resolve","strategy":"prefer_ipv4"}` | 1.11 / 1.13 | error | same |
| Inbound `udp_disable_domain_unmapping`, `udp_timeout` (listen-type) | inbound field | `route-options` rule (`udp_disable_domain_unmapping`, `udp_timeout`) | 1.11 / 1.13 | legacy inbound struct rejected | option/rule_action.go:167-176 |
| Outbound `type:"dns"` | dns-out | route rule `{"protocol":"dns","action":"hijack-dns"}` | 1.11 / 1.13 | error | option/outbound.go:45 |
| Outbound `type:"block"` | block-out | rule `{"action":"reject"}` | 1.11 (documented "removed 1.13") | **still registered, constructor emits no deprecation** (include/registry.go `block.RegisterOutbound`; no E.New/deprecated in protocol/block), but prefer `reject` | include/registry.go; docs/deprecated.md "Legacy special outbounds" |
| direct `override_address`/`override_port` | outbound | rule `{"action":"route-options","override_address":..,"override_port":..}` | 1.11 / 1.13 | error | option/direct.go:36 |
| WireGuard outbound | `outbounds[type=wireguard]` | `endpoints[{"type":"wireguard","tag":..,"address":[..],"private_key":..,"peers":[{"address":..,"port":..,"public_key":..,"allowed_ips":[..]}]}]` | 1.11 / 1.13 | error | include/registry.go:180; docs/migration.md:1086-1156 |
| TUN `inet4_address`/`inet6_address` (+route_address, route_exclude_address variants) | split | `address`, `route_address`, `route_exclude_address` | 1.10 / 1.12 | error | protocol/tun/inbound.go:64-68; option/tun.go:18,33,35,59-69 |
| TUN `gso` | | delete | 1.11 / 1.12 | error | protocol/tun/inbound.go:71 |
| TUN `endpoint_independent_nat` | | delete (new `udp_mapping`/`udp_filtering`, 1.14) | 1.14 changes | parsed, not used by inbound | option/tun.go:49-50,71 |
| geoip / geosite rules | `"geoip":"ir"`, `"geosite":"ads"` | `"rule_set":["geoip-ir"]` + `route.rule_set` (`type:"remote"`/`"local"`, `.srs`) | 1.8 / 1.12 | error in rules; `route.geoip`/`route.geosite` blocks are still parsed (delete them) | route/rule/rule_default.go:125-131; option/route.go:6-7 |
| `rule_set_ipcidr_match_source` | | `rule_set_ip_cidr_match_source` | 1.10 / 1.11 | error | route/rule/rule_default.go:289 |
| Remote rule-set `download_detour` | `"download_detour":"proxy"` | `"http_client":{"detour":"proxy"}` or tag of `http_clients[]` | 1.14 / 1.16 | warning | option/rule_set.go:184-187; experimental/deprecated/constants.go |
| Remote rule-set with no HTTP client | (implicit default outbound) | `"http_clients":[{"tag":"dl","detour":"proxy"}]`, `"route":{"default_http_client":"dl"}` | 1.14 / 1.16 | warning | box.go:390; option/options.go:23; option/route.go:23 |
| DNS `independent_cache` | `true` | delete (cache now per-transport) | 1.14 / 1.16 | warning | dns/router.go:68; docs/migration.md:166-191 |
| `cache_file.store_rdrc` | | `store_dns: true` | 1.14 / 1.16 | warning | experimental/cachefile/cache.go:91-92; docs/migration.md:192-226 |
| DNS rule `ip_cidr`/`ip_is_private`/`rule_set_ip_cidr_accept_empty` as address filter | filter fields | `{"action":"evaluate","server":..}` then rule with `"match_response":true` + `respond`/route | 1.14 / 1.16 | warning; error if mixed with new fields | dns/router.go:166,269-274; docs/migration.md:105-165 |
| DNS rule action `strategy` (also where 1.12 told you to move per-server `strategy`, docs/migration.md:670-710) | `"strategy":"ipv4_only"` in rule | global `dns.strategy`; `domain_resolver.strategy` / route `resolve.strategy` for outbound/route lookups. A per-DNS-rule warning-free equivalent is UNVERIFIED (none documented; docs/configuration/dns/rule_action.md:99-107) | 1.14 / 1.16 | warning; error if mixed with new fields | dns/router.go:169,1465; option/rule_action.go:241 |
| `tls.acme` (server side only) | | `certificate_providers` + `tls.certificate_provider` | 1.14 / 1.16 | warning | common/tls/std_server.go:320 |
| Hysteria v1 `recv_window_conn`,`recv_window`,`recv_window_client`,`max_conn_client`,`disable_mtu_discovery` | | `connection_receive_window`, `stream_receive_window`, `disable_path_mtu_discovery` (QUIC fields) | 1.14 / 1.16 | accepted | option/hysteria.go:17-51; docs/changelog.md:404-409 |
| ECH `pq_signature_schemes_enabled`,`dynamic_record_sizing_disabled` | | delete | 1.12 / 1.13 | **error** when set true | common/tls/ech.go:40-42,87; option/tls.go:230-244 |
| clash_api `store_mode/store_selected/store_fakeip/cache_file/cache_id` | | `experimental.cache_file{enabled,path,cache_id,store_fakeip}` | 1.8 | error | experimental/clashapi/server.go:99-100 |
| ShadowsocksR, `ccm`/`ocm` services | | delete | 1.6 / 1.14.10 | error | include/registry.go:171-189 |

### 1.2 Unchanged
`ntp{enabled,server,server_port,interval}` (option/ntp.go:5-8 plus embedded server/dial fields; dial-field rules apply,
so a domain `ntp.server` needs a resolver). `experimental.clash_api` current keys: external_controller, external_ui,
external_ui_download_url, external_ui_download_detour, secret, default_mode, access_control_allow_origin,
access_control_allow_private_network (option/experimental.go:22-30). `cache_file`: enabled, path, cache_id,
store_fakeip, rdrc_timeout, store_dns (option/experimental.go:12-19).

### 1.3 Behaviour changes without field changes (1.14)
- `ip_version`/`query_type` DNS rule items now also apply to internal lookups (docs/migration.md:227-255).
- TUN has new `dns_mode` (`disabled|native|hijack`) and `dns_address`; hijacks interface DNS by default (option/tun.go:19-20; docs/changelog.md 1.14.0 note 19).
- `clash_api.external_ui_download_detour` was not found in the deprecation list; whether it warns because of the HTTP-client unification is UNVERIFIED.

## 2. Protocols and transports

### 2.1 Outbound types (include/registry.go, `OutboundRegistry`; names constant/proxy.go:3-48)
Required = `==Required==` markers in docs/configuration/outbound/<type>.md; all fields = option/<file>.go.
Dial fields (2.6) apply to every one.

| type | required | notable optional | build tag | added |
|---|---|---|---|---|
| direct | - | - | - | |
| block | - | - | - | (docs call it removed; still registered) |
| bridge | - | | - | **1.14** (L3 forwarding) |
| selector | outbounds | default, interrupt_exist_connections | - | |
| urltest | outbounds | url, interval, tolerance, idle_timeout, interrupt_exist_connections | - | |
| socks | server, server_port | version, username, password, network, udp_over_tcp | - | |
| http | server, server_port | username, password, path, headers, tls | - | |
| shadowsocks | server, server_port, method, password | plugin, plugin_opts, network, udp_over_tcp, multiplex | - | |
| vmess | server, server_port, uuid | security, alter_id, global_padding, authenticated_length, network, tls, packet_encoding(packetaddr/xudp), multiplex, transport | - | |
| vless | server, server_port, uuid | flow (only `xtls-rprx-vision`), network, tls, packet_encoding (default xudp), multiplex, transport | - | |
| trojan | server, server_port, password | network, tls, multiplex, transport | - | |
| naive | server, server_port, tls | username, password, insecure_concurrency, extra_headers, udp_over_tcp, quic, quic_congestion_control, *_receive_window | **with_naive_outbound** | **1.13** |
| hysteria | server, server_port, up/up_mbps (+down), tls | server_ports, hop_interval, obfs, auth/auth_str, QUIC fields | with_quic | |
| hysteria2 | server, server_port, tls (or `realm{server_url,realm_id,stun_servers}`) | server_ports, hop_interval, hop_interval_max, up_mbps, down_mbps, obfs{type: salamander/gecko,password}, password, bbr_profile, disable_chrome_parrot, realm, QUIC fields | with_quic | realm/gecko/bbr_profile **1.14** |
| tuic | server, server_port, uuid, tls | password, congestion_control, udp_relay_mode, udp_over_stream, zero_rtt_handshake, heartbeat | with_quic | |
| shadowtls | server, server_port, tls | version, password | - | |
| anytls | server, server_port, password, tls | idle_session_check_interval, idle_session_timeout, min_idle_session, client_metadata (1.13.16) | - | **1.12** |
| snell | server, server_port, version, psk | userkey, reuse, network | - | **1.14** |
| ssh | server | server_port, user, password, private_key(_path,_passphrase), host_key, host_key_algorithms, client_version, cipher, mac, kex_algorithm (last three 1.14) | - | |
| tor | - | executable_path, extra_args, data_directory, torrc | - (embedded Tor: with_embedded_tor, off) | |

Removed: `wireguard` outbound, `dns` outbound, `shadowsocksr` (stubs/errors, include/registry.go:171-181; option/outbound.go:45).

Shadowsocks methods include 2022-blake3-aes-128-gcm / aes-256-gcm / chacha20-poly1305, AEAD and legacy stream ciphers (docs/configuration/outbound/shadowsocks.md:42-62).

### 2.2 Endpoint types (include/registry.go `EndpointRegistry`)
| type | required | tag | added |
|---|---|---|---|
| wireguard | address, private_key, peers[].public_key, peers[].allowed_ips (peers[].address/port for a client) | with_wireguard | 1.11 |
| tailscale | none required (state_directory, auth_key, control_url, exit_node, accept_routes...) | with_tailscale | **1.12** (ssh_server, taildrop 1.14) |
| openconnect | server (token.mode if token used) | with_openconnect | **1.14** |
| openvpn-client | servers[].server / server_port (or server/server_port) | with_openvpn | **1.14** |
| openvpn-server | address, tls... | with_openvpn | **1.14** |
Fields: option/{wireguard,tailscale,openconnect,openvpn}.go.

1.12 additions confirmed: tailscale endpoint/DNS, anytls, TLS fragment/record_fragment (docs/changelog.md:2061-2200, 1.12.0 notes).
Other 1.14 additions: inbound `cloudflared` (with_cloudflared), services `api`, `usbip-server/-client` (with_usbip), `hysteria-realm` (with_quic), certificate providers (acme/tailscale/cloudflare-origin-ca), network_namespaces, DNS server types `mdns`, plus `resolved`.
DNS server types registered: tcp, udp, tls, https, hosts, local, mdns, fakeip, resolved, quic, h3 (with_quic), dhcp (with_dhcp), tailscale, openconnect, openvpn (include/registry.go `DNSTransportRegistry`).

### 2.3 V2Ray transports (option/v2ray_transport.go:15; constant/v2ray.go)
| type | fields (option/v2ray_transport.go) |
|---|---|
| http | host[], path, method, headers, idle_timeout, ping_timeout (:85-92) |
| ws | path, headers, max_early_data, early_data_header_name (:94-99) |
| quic | no fields (:101), needs with_quic and TLS |
| grpc | service_name, idle_timeout, ping_timeout, permit_without_stream (:103-108); official builds use grpc-lite (`with_grpc` not in default tags; transport/v2ray/grpc_lite.go:1) |
| httpupgrade | host, path, headers (:111-115) |
**No xhttp/splithttp and no mKCP** (the enum is exactly http,ws,quic,grpc,httpupgrade; docs/configuration/shared/v2ray-transport.md:23 lists no mKCP).

### 2.4 Outbound TLS (option/tls.go:107-136)
enabled, engine(`go|apple|windows`, 1.14), disable_sni, server_name, insecure, alpn, min_version, max_version, cipher_suites,
curve_preferences (1.13), certificate(_path), certificate_public_key_sha256 (**pinning**, 1.13, base64 list; removed for naive),
client_certificate(_path)/client_key(_path) (mTLS 1.13), fragment, fragment_fallback_delay, record_fragment (1.12),
spoof, spoof_method (1.14, needs elevated privileges, docs/configuration/shared/tls.md:662-690),
kernel_tx, kernel_rx (kTLS 1.13; Linux 5.1+, common/ktls/ktls.go:1 `linux && go1.25 && badlinkname`), handshake_timeout (1.14),
ech{enabled,config[],config_path,query_server_name} (:235-245),
utls{enabled,fingerprint: chrome|firefox|edge|safari|360|qq|ios|android|random|randomized|chrome_psk*|chrome_pq*} (:247-250; build tag with_utls),
reality{enabled,public_key,short_id} (:252-256) — **requires utls.enabled** (common/tls/reality_client.go:58).
Route-level equivalents: route-options `tls_fragment`, `tls_record_fragment`, `tls_spoof` (option/rule_action.go:178-182).

### 2.5 Multiplex and Brutal (option/multiplex.go:9-23)
`multiplex{enabled, protocol: h2mux|smux|yamux, max_connections, min_streams, max_streams, padding, brutal{enabled,up_mbps,down_mbps}}`
on shadowsocks, vmess, vless, trojan. h2mux is the default; a sing-box server (1.3-beta9+ note) is expected (docs/configuration/shared/multiplex.md:56,80). Brutal server requirements: Linux + `brutal` kernel module (docs/configuration/shared/tcp-brutal.md `Server Requirements`); client-side OS limits UNVERIFIED.
Xray mux.cool interoperability: not one of the listed protocols (smux/yamux/h2mux, multiplex.md:50-56); incompatibility is an inference.

### 2.6 Dial fields (option/outbound.go:80-112)
detour, bind_interface, inet4_bind_address, inet6_bind_address, bind_address_no_port (1.13), protect_path, routing_mark, reuse_addr, netns,
connect_timeout, tcp_fast_open, tcp_multi_path, disable_tcp_keep_alive / tcp_keep_alive / tcp_keep_alive_interval (1.13), udp_fragment,
domain_resolver (string tag or object: server, timeout, strategy, disable_cache, disable_optimistic_cache, rewrite_ttl, client_subnet; :114-121),
network_strategy, network_type, fallback_network_type, fallback_delay. `domain_strategy` = removed/fatal.

## 3. Running as a CLI child process

- **stdin works**: the config path literal `stdin` reads standard input: `sing-box run -c stdin` (cmd/sing-box/cmd_run.go:49-57). Flags: `-c/--config` (repeatable), `-C/--config-directory`, `-D/--directory`, `--disable-color` (cmd/sing-box/cmd.go:34-37). `-c -` is not special.
- **check**: `sing-box check -c <file|stdin>` builds a `box.New` instance and closes it (cmd/sing-box/cmd_check.go). Also `sing-box format`.
- **SIGHUP** reloads: re-runs `check()`, on success closes and restarts (cmd_run.go:190-215). With `-c stdin`, stdin is already consumed, so a SIGHUP reload would read empty input and log "reload service" error (inference from :49-57 + :200-205; not executed). Restart the process instead.
- **Passing an open TUN fd: not possible from the CLI.** No JSON field (option/tun.go:14-72; `platform` only holds `http_proxy`, option/tun_platform.go:5-7), no flag, no env var (only env reads near TUN: `DISABLE_NFTABLES`, protocol/tun/inbound.go:269). `tun.Options.FileDescriptor` (sing-tun tun.go:110) is set only by libbox `OpenInterface` (experimental/libbox/service.go:81). Without a PlatformInterface, the inbound calls `tun.New` and opens /dev/net/tun itself (protocol/tun/inbound.go:444-449), which an unprivileged Android app cannot do.
  Options for Android: (a) libbox in-process (supported way), or (b) keep the CLI with a SOCKS/mixed inbound and feed the VpnService fd to a separate tun2socks.
- **Socket protection for a child process**: dial field `protect_path` (option/outbound.go:90; common/dialer/default.go:158-160) sends every outbound socket fd via SCM_RIGHTS to a unix-domain socket server and waits for 1 byte back (SagerNet/sing common/control/protect_unix.go @7151e5119da6). The host app can run that server and call `VpnService.protect(fd)`. Alternative: exclude the app's own UID with `addDisallowedApplication` (Android API, not from sing-box). No platform gate in code (common/dialer/default.go:158-161; unix builds, so Android). `protect_path` is not described in docs/configuration/shared/dial.md (undocumented, may change). Whether it covers every socket (e.g. DNS `local`) is UNVERIFIED.
- Running the desktop CLI build on Android unprivileged (netlink restrictions on Android 10+) is UNVERIFIED; use the android release assets (section 6).

## 4. libbox (`experimental/libbox`, v1.14.11)

### 4.1 What changed vs 1.11 / 1.12
Verified by reading v1.11.15 and v1.12.0 `experimental/libbox/{service,command_server,setup}.go` via GitHub API:
old = `NewService(configContent, platformInterface) (*BoxService, error)` + `BoxService.Start/Close`, and
`NewCommandServer(handler, maxLines)` + `SetService(boxService)`.
**1.14: `NewService`, `BoxService`, `SetService` are gone.** The CommandServer owns the service:
`NewCommandServer(handler, platformInterface)` (command_server.go:55). The command protocol is now **gRPC** (daemon/started_service.proto; command_client.go:27,161). v1.13.0 already has `NewCommandServer(handler, platformInterface)` + `StartOrReloadService` and no `NewService`/`BoxService`: **changed in 1.13.0**.

### 4.2 Lifecycle
1. `Setup(*SetupOptions)` once per process (setup.go:115). Fields (setup.go:49-70): BasePath, WorkingPath, TempPath, FixAndroidStack, CommandServerListenPort (0 = unix socket `BasePath/command.sock`, command_server.go:~145; else TCP 127.0.0.1:port), CommandServerSecret, LogMaxLines, Debug, CrashReportSource, AppVersion, AppMarketingVersion, OomKillerEnabled, OomKillerDisabled, OomMemoryLimit (bytes), PowerReportEnabled, PlatformMetadata (setup.go:49-66). `ReloadSetupOptions` (setup.go:90), `SetLocale`, `Version`, `GoVersion`.
2. `server := NewCommandServer(handler, platform)`; `server.Start()`.
3. `server.StartOrReloadService(configContent, *OverrideOptions{AutoRedirect, IncludePackage, ExcludePackage})` (command_server.go:195-213). Same call reloads. OverrideOptions is dereferenced, so pass non-nil.
4. `server.CloseService()`; then `server.Close()`.
Also: `Pause()`, `Wake()`, `WakeNow()`, `ResetNetwork()`, `UpdateWIFIState()`, `NeedWIFIState()`, `NeedFindProcess()`, `RecordScreenState(on)`, `SetError(msg)`, `WriteMessage(level,msg)`.
Memory: no exported `SetMemoryLimit` (grep: none); set `OomMemoryLimit` (iOS defaults to the NetworkExtension limit; Go soft limit = 80%) (setup.go:99-111).
Config helpers (config.go): `CheckConfig(string) error` (:56, builds box with stub platform), `FormatConfig(string) (*StringBox, error)`, `ParseConfig`, `HasTunInbound`, `GenerateConfigSchema`.

### 4.3 CommandServerHandler (command_server.go:45-53)
ServiceStop, ServiceReload, GetSystemProxyStatus, SetSystemProxyEnabled, TriggerNativeCrash, WriteDebugMessage, ConnectSSHAgent() (int32, error).

### 4.4 PlatformInterface — full list (platform.go:5-33)
LocalDNSTransport, UsePlatformAutoDetectInterfaceControl, AutoDetectInterfaceControl(fd), OpenTun(TunOptions)(int32), FindConnectionOwner(ipProtocol, srcAddr, srcPort, dstAddr, dstPort)(*ConnectionOwner), StartDefaultInterfaceMonitor(listener), CloseDefaultInterfaceMonitor(listener), GetInterfaces, UnderNetworkExtension, UnderAppStore, IncludeAllNetworks, ReadWIFIState, ClearDNSCache, SendNotification, CancelNotification(identifier,typeID), StartNeighborMonitor, CloseNeighborMonitor, RegisterMyInterface(name), UsePlatformShell, CheckPlatformShell, OpenShellSession(user,command,environ,term,rows,cols), LookupUser, LookupSFTPServer, ReadSystemSSHHostKey, TailscaleHostname, UsePlatformBridge, CreateBridge(*BridgeOptions).
Related: `InterfaceUpdateListener{UpdateDefaultInterface(name,index,isExpensive,isConstrained); UpdateNetworkPath(path)}` (platform.go:90-93); `BridgeSession{FileDescriptor,Name,Inet6Active,SetEgress,Close}`.
`TunOptions` getters (tun.go:18-40): Inet4/6Address, DNSMode, DNSServerAddress (error), MTU, AutoRoute, StrictRoute, Inet4/6RouteAddress, Inet4/6RouteExcludeAddress, Inet4/6RouteRange, Include/ExcludePackage, IsHTTPProxyEnabled, HTTPProxyServer, HTTPProxyServerPort, HTTPProxyBypassDomain, HTTPProxyMatchDomain.
Android: `Libbox` dups the fd returned by OpenTun (service.go:~75-81), so it feeds `tun.Options.FileDescriptor`. Apple: `GetTunnelFileDescriptor()` (tun_darwin.go:11).

### 4.5 CommandClient
`NewCommandClient(handler, *CommandClientOptions{AddCommand(cmd), StatusInterval})`, `NewStandaloneCommandClient()`, `NewRemoteCommandClient`, `NewStandaloneRemoteCommandClient`; `Connect()`, `ConnectWithFD(fd)`, `Disconnect()`.
Subscriptions (command.go): CommandLog(first), CommandStatus, CommandGroup, CommandClashMode, CommandConnections, CommandOutbounds.
StatusMessage (command_types.go:29-39): Memory, Goroutines, ConnectionsIn, ConnectionsOut, TrafficAvailable, Uplink, Downlink, UplinkTotal, DownlinkTotal.
Handler (command_client.go:48-61): Connected, Disconnected, SetDefaultLogLevel, ClearLogs, WriteLogs, WriteStatus, WriteGroups, WriteOutbounds, InitializeClashMode, UpdateClashMode, WriteConnectionEvents.
Actions: SelectOutbound(group,outbound), URLTest(tag), SetClashMode, CloseConnection(id), CloseConnections, ServiceReload, ServiceClose, ClearLogs, Get/SetSystemProxy..., GetDeprecatedNotes, GetStartedAt, GetAPIVersion, SetGroupExpand, StartNetworkQualityTest, StartSTUNTest (plus tailscale/openvpn/openconnect/usb ones).

### 4.6 Official clients usage
- android: `setup(createSetupOptions(...))` in Application.kt `setupLibbox()` (android:app/src/main/java/io/nekohasekai/sfa/Application.kt:~108-135); `bg/BoxService.kt:55` implements CommandServerHandler, `:114` newCommandServer, `:116` start, `:169,237` startOrReloadService, `:125-127` pause/wake; `bg/VPNService.kt:24` implements `bg/PlatformInterfaceWrapper.kt:75`.
- android consumes prebuilt `app/libs/libbox.aar` (play/other flavors) and `libbox-legacy.aar` (otherLegacy) (android:app/build.gradle.kts:189-192). The default branch is already 1.15.0-beta (android:version.properties: VERSION_NAME=1.15.0-beta.6, GO_VERSION=go1.27.5), so copy from a 1.14 revision when matching 1.14.11. Apple default branch may likewise be ahead (UNVERIFIED which version).
- apple consumes `Libbox.xcframework` copied into the repo root by the build tool (cmd/internal/build_libbox/main.go buildApple tail). Swift implementation not inspected (UNVERIFIED).

### 4.7 Build invocation (cmd/internal/build_libbox/main.go)
Toolchain: `go.mod` `go 1.26.0` (go.mod:3); CI uses Go 1.26.12 (.github/workflows/build.yml:57,148,702). JDK must be OpenJDK 17 (checkJavaVersion).
gomobile fork `github.com/sagernet/gomobile`: `make lib_install` installs `cmd/gomobile` and `cmd/gobind` **v0.1.13** (Makefile:261-263; CI runs `make lib_install`, build.yml:~726) while go.mod:40 pins the module at v0.1.12.
`make lib_android` = `go run ./cmd/internal/build_libbox -target android` (Makefile:255-256); `lib_apple` likewise.

Android:
```
gomobile bind -v -o libbox.aar -target android -androidapi 24 -javapkg=io.nekohasekai -libname=box \
  -trimpath -buildvcs=false \
  -ldflags "-X github.com/sagernet/sing-box/constant.Version=<ver> -X runtime.godebugDefault=multipathtcp=0,tlssha1=1 -checklinkname=0 -s -w -buildid=" \
  -tags with_gvisor,with_quic,with_wireguard,with_utls,with_naive_outbound,with_clash_api,with_usbip,with_openvpn,with_openconnect,http2legacy,badlinkname,tfogo_checklinkname0,with_tailscale,ts_omit_logtail,ts_omit_ssh,ts_omit_drive,ts_omit_taildrop,ts_omit_webclient,ts_omit_doctor,ts_omit_capture,ts_omit_kube,ts_omit_aws,ts_omit_synology,ts_omit_bird \
  ./experimental/libbox
```
Legacy variant: `-androidapi 21`, output libbox-legacy.aar, without with_naive_outbound.
Java package is `io.nekohasekai.libbox` (experimental/libbox/ffi.json).

Apple:
```
gomobile bind -v -target ios,iossimulator,tvos,tvossimulator,macos -libname=box -tags-not-macos=with_low_memory \
  -iosversion=15.0 -macosversion=13.0 -tvosversion=17.0 -trimpath -buildvcs=false -ldflags "<same>" \
  -tags <android list>,with_dhcp,grpcnotrace ./experimental/libbox
```
Output Libbox.xcframework.
Note: **Android libbox is built without with_dhcp, with_acme, with_cloudflared, with_v2ray_api, with_grpc**.
Open lead: `experimental/libbox/ffi.json` defines builds `android-main`, `android-legacy`, `apple`, `windows` (:126; windows/amd64, C#/NuGet `SagerNet.Libbox`, :228-236). No consumer found in Makefile or build.yml; C-ABI use from Flutter is UNVERIFIED.

Client revisions pinned by v1.14.11 (`git ls-tree HEAD clients/`): android 7c8204b4ae8dcb27b58c549ab5c37984d7703682, apple 072d7c659d0500173d3edc8a915a8e5a3954a127. The notes' `android:`/`apple:` line numbers are from the newer default branches.

## 5. Stats and control without libbox

### 5.1 Clash API (`experimental.clash_api`, build tag with_clash_api, in all official builds)
Auth: `Authorization: Bearer <secret>`; WebSocket upgrades may use `?token=<secret>` (experimental/clashapi/server.go authentication(), ~:170-200). Secret empty = no auth. Default CORS origin `*`.
Routes (server.go route block ~:118-140):
| Endpoint | Method | Notes |
|---|---|---|
| `/` , `/version` | GET | |
| `/traffic` | GET (chunked JSON or WS) | `{"up":..,"down":..}` per second (server.go `Traffic`) |
| `/logs?level=` | GET/WS | `{"type","payload"}` |
| `/memory` | GET/WS | `{"inuse","oslimit"}` (api_meta.go) |
| `/connections` (`?interval=ms` with WS) ; `/connections/{id}` | GET, DELETE | connections.go |
| `/proxies`, `/proxies/{name}` | GET | |
| `/proxies/{name}` | PUT `{"name":"<outbound>"}` | select in a selector (proxies.go:~166) |
| `/proxies/{name}/delay?timeout=ms&url=` | GET | `timeout` required (int16, max 32767); `url` starting `http://` is silently ignored in favour of the default (proxies.go:215-231) |
| `/group`, `/group/{name}`, `/group/{name}/delay?url=&timeout=` | GET | api_meta_group.go |
| `/configs` | GET, PATCH `{"mode":..}`, PUT | mode and `mode-list` (configs.go:28-63) |
| `/rules` | GET | |
| `/cache/fakeip/flush`, `/cache/dns/flush` | POST | cache.go |
| `/dns/query` | GET | dns.go |
| `/upgrade/ui`, `/gc` | POST/PUT | |
| `/providers/*`, `/script`, `/profile` | | compatibility stubs |
No Clash API endpoint was found to be removed or marked deprecated in 1.14 beyond the old cache options (section 1); the docs note is at docs/configuration/experimental/clash-api.md:124+.

### 5.2 v2ray_api
Still exists (experimental/v2rayapi/, option/experimental.go:8,44-53: `listen`, `stats{enabled,inbounds,outbounds,users}`; gRPC StatsService) but requires build tag **with_v2ray_api, not in any official release tag set**.

### 5.3 New third path: `services[{ "type":"api" }]` (1.14) — docs/configuration/service/api.md
gRPC + gRPC-Web server, `{"type":"api","listen":"127.0.0.1","listen_port":9095 /* arbitrary example port */,"secret":"..","access_control_allow_origin":[],"access_control_allow_private_network":false,"dashboard":{..},"tls":{}}`; auth `authorization: Bearer <secret>` metadata. Registered without a build tag (include/registry.go ServiceRegistry). It serves `daemon.StartedService` (service/api/server.go:68-73). Schema: daemon/started_service.proto (SubscribeStatus, SubscribeLog, SubscribeGroups, SelectOutbound, URLTest, SetClashMode, SubscribeConnections, CloseConnection, SubscribeOutbounds ...).
CLI client: `sing-box api --url <url> --secret <s> <status|logs|mode list|mode set|group list|group select|group urltest|connection list|close|outbounds|version|networkquality|stun>` (env `BOX_API_URL`, `BOX_API_SECRET`; cmd/sing-box/cmd_api.go:56-57, cmd_api_*.go).

## 6. Official release assets, v1.14.11 (`gh api repos/SagerNet/sing-box/releases/tags/v1.14.11`, 164 assets)

Archive layout: directory `<asset name without extension>/` containing LICENSE + binary (+ library) (build.yml:~455-465, 644-671).

| target | asset |
|---|---|
| windows amd64 | `sing-box-1.14.11-windows-amd64.zip` (sing-box.exe + libcronet.dll) |
| windows arm64 | `sing-box-1.14.11-windows-arm64.zip` |
| windows 386 / legacy | `sing-box-1.14.11-windows-386.zip`, `...-windows-{amd64,386}-legacy-windows-7.zip` |
| linux amd64 | `sing-box-1.14.11-linux-amd64.tar.gz` (purego build, ships libcronet.so), `-glibc.tar.gz`, `-musl.tar.gz` |
| linux arm64 | `sing-box-1.14.11-linux-arm64.tar.gz`, `-glibc.tar.gz`, `-musl.tar.gz` |
| darwin | `sing-box-1.14.11-darwin-amd64.tar.gz`, `-darwin-arm64.tar.gz`, `-darwin-amd64-legacy-macos-10.13.tar.gz` |
| android CLI | `sing-box-1.14.11-android-{arm64,arm,amd64,386}.tar.gz` (NDK API 23, CGO) |
| GUI clients | `SFA-1.14.11-*.apk`, `SFM-*.pkg`, `SFW-1.14.11-{x64,arm64}.exe`, `SFL-*`, `SFI-*.deb` |
No libbox.aar / Libbox.xcframework assets exist (name list contains none): build libbox yourself.

- **Checksums**: no checksum file among the assets; only the GitHub API `digest` field (`sha256:...`) per asset.
- **wintun**: embedded. `sing-tun/internal/wintun/dll_windows_amd64.go:12` `//go:embed amd64/wintun.dll` (sing-tun @72d5a0b1f096, loaded from memory). No separate wintun.dll needed.
- **libcronet**: the `naive` outbound needs `libcronet.dll` next to sing-box.exe on Windows (docs/changelog.md 1.13.0 note 1); Linux default archive ships `libcronet.so`.

Build tags (release/):
- `DEFAULT_BUILD_TAGS` (darwin non-legacy, linux naive variants): with_gvisor,with_quic,with_dhcp,with_wireguard,with_utls,with_acme,with_clash_api,with_tailscale,with_cloudflared,with_naive_outbound,with_usbip,with_openvpn,with_openconnect,http2legacy,badlinkname,tfogo_checklinkname0
- `DEFAULT_BUILD_TAGS_WINDOWS` (windows amd64/arm64): same + with_purego
- `DEFAULT_BUILD_TAGS_OTHERS` (**android CLI**, windows 386/win7, other linux arches): same **without with_naive_outbound** (legacy builds also drop with_usbip)
- linux variant suffix adds with_purego (default archive) or with_musl. (build.yml:~226-240)
- Not included anywhere: with_v2ray_api, with_grpc, with_embedded_tor.
- LDFLAGS (release/LDFLAGS): `-X runtime.godebugDefault=multipathtcp=0,tlssha1=1 -checklinkname=0`

## 7. TUN inbound on desktop (1.14)

Official client example (docs/manual/proxy/client.md:108-200; route rules sniff, `protocol:dns` -> hijack-dns, `ip_is_private` -> direct, `default_domain_resolver`, `auto_detect_interface`): `{"type":"tun","address":["172.19.0.1/30","fdfe:dcba:9876::1/126"],"auto_route":true,"strict_route":true}` plus route `sniff`, `hijack-dns`, `auto_detect_interface`.

Recommended minimal additions to the config in section 8:
```json
{
  "inbounds": [{
    "type": "tun", "tag": "tun-in",
    "address": ["172.19.0.1/30", "fdfe:dcba:9876::1/126"],
    "auto_route": true,
    "strict_route": true,
    "stack": "mixed"
  }],
  "route": {
    "auto_detect_interface": true,
    "rules": [
      { "action": "sniff" },
      { "type": "logical", "mode": "or", "rules": [{ "protocol": "dns" }, { "port": 53 }], "action": "hijack-dns" }
    ]
  }
}
```
- `stack`: system|gvisor|mixed; default `mixed` when built with gVisor (docs/configuration/inbound/tun.md:553).
- `dns_mode` defaults to `hijack` when auto_route is on (tun.md:246, 1.14).
- `auto_route` requires `route.auto_detect_interface` / `default_interface` / `bind_interface` to avoid loops (tun.md:303; route/index.md:82-90, Linux/Windows/macOS only).
- `auto_redirect` (Linux) is recommended by the example comment; `strict_route` semantics differ per OS (tun.md:428).
- Privileges: Linux: CAP_NET_ADMIN (+CAP_NET_RAW etc.; release/config/sing-box.service:9-10) or root; `netns` mode can avoid root (tun.md:215). Windows: Administrator; macOS: root — **UNVERIFIED in sing-box sources** (not stated in tun.md; only tun.md:196 mentions non-privileged mode does not configure addresses/MTU).

## 8. Minimal client config for 1.14.11 (NOT executed; keys checked against option/*.go)

```json
{
  "log": { "level": "info", "timestamp": true },
  "dns": {
    "servers": [
      { "type": "local", "tag": "local" },
      { "type": "https", "tag": "remote", "server": "1.1.1.1", "detour": "proxy" }
    ],
    "final": "remote",
    "strategy": "prefer_ipv4"
  },
  "inbounds": [
    { "type": "mixed", "tag": "mixed-in", "listen": "127.0.0.1", "listen_port": 2080 }
  ],
  "outbounds": [
    {
      "type": "vless", "tag": "proxy",
      "server": "example.com", "server_port": 443,
      "uuid": "00000000-0000-0000-0000-000000000000",
      "flow": "xtls-rprx-vision",
      "tls": {
        "enabled": true,
        "server_name": "www.microsoft.com",
        "utls": { "enabled": true, "fingerprint": "chrome" },
        "reality": { "enabled": true, "public_key": "REPLACE_WITH_PUBLIC_KEY", "short_id": "0123456789abcdef" }
      }
    },
    { "type": "direct", "tag": "direct" }
  ],
  "route": {
    "rules": [
      { "action": "sniff" },
      { "protocol": "dns", "action": "hijack-dns" },
      { "ip_is_private": true, "action": "route", "outbound": "direct" }
    ],
    "final": "proxy",
    "auto_detect_interface": true,
    "default_domain_resolver": "local"
  },
  "experimental": {
    "clash_api": { "external_controller": "127.0.0.1:9090", "secret": "CHANGE_ME" }
  }
}
```
(`public_key` must be a real X25519 reality key or startup fails.) On Android/iOS libbox, `auto_detect_interface` is served by the PlatformInterface; for an Android CLI child process remove it and use `protect_path` or app exclusion (section 3; behaviour UNVERIFIED).
