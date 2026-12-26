/// A proxy protocol that at least one of the two cores can run.
enum ProxyProtocol {
  /// VLESS.
  vless('vless', 'VLESS'),

  /// VMess.
  vmess('vmess', 'VMess'),

  /// Trojan.
  trojan('trojan', 'Trojan'),

  /// Shadowsocks, including the 2022 ciphers.
  shadowsocks('ss', 'Shadowsocks'),

  /// Hysteria 2.
  hysteria2('hysteria2', 'Hysteria2'),

  /// Hysteria 1.
  hysteria('hysteria', 'Hysteria'),

  /// TUIC v5.
  tuic('tuic', 'TUIC'),

  /// WireGuard.
  wireguard('wireguard', 'WireGuard'),

  /// SSH used as a proxy.
  ssh('ssh', 'SSH'),

  /// SOCKS4, SOCKS4a or SOCKS5.
  socks('socks', 'SOCKS'),

  /// HTTP proxy, over TLS when the profile has TLS enabled.
  http('http', 'HTTP'),

  /// AnyTLS.
  anytls('anytls', 'AnyTLS'),

  /// NaïveProxy over HTTP/2 or QUIC.
  naive('naive', 'Naive'),

  /// Snell v4 and v6.
  snell('snell', 'Snell'),

  /// MASQUE (CONNECT-IP), including Cloudflare WARP.
  masque('masque', 'MASQUE'),

  /// ShadowTLS. Only useful as the detour of another profile.
  shadowtls('shadowtls', 'ShadowTLS'),

  /// An outbound taken verbatim from a core's own JSON.
  custom('custom', 'Custom');

  const ProxyProtocol(this.scheme, this.displayName);

  /// Canonical share-link scheme.
  final String scheme;

  /// Name for display.
  final String displayName;
}
