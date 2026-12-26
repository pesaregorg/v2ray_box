import 'json_values.dart';

/// The security layer under the transport.
enum TlsSecurity {
  /// No TLS.
  none,

  /// Ordinary TLS.
  tls,

  /// REALITY.
  reality,
}

/// TLS or REALITY client settings of a profile.
class TlsSettings {
  /// Creates TLS settings; the default is no TLS.
  const TlsSettings({
    this.security = TlsSecurity.none,
    this.serverName,
    this.alpn = const [],
    this.fingerprint,
    this.insecure = false,
    this.ech,
    this.pinnedCertSha256,
    this.verifyNames,
    this.publicKey,
    this.shortId,
    this.spiderX,
    this.mldsa65Verify,
  });

  /// Which security layer is used.
  final TlsSecurity security;

  /// SNI (`sni`).
  final String? serverName;

  /// ALPN protocol list (`alpn`).
  final List<String> alpn;

  /// uTLS fingerprint (`fp`).
  final String? fingerprint;

  /// Skip certificate verification. Xray-core no longer has this; see
  /// `ProxyProfile.unsupportedReason`.
  final bool insecure;

  /// Encrypted Client Hello: a base64 ECHConfigList, or a DNS source such as
  /// `cloudflare-ech.com+https://1.1.1.1/dns-query` (`ech`).
  final String? ech;

  /// Comma-separated hex SHA-256 hashes of accepted certificates (`pcs`).
  /// Xray only.
  final String? pinnedCertSha256;

  /// Comma-separated names the certificate is verified against instead of the
  /// SNI (`vcn`). Xray only.
  final String? verifyNames;

  /// REALITY public key (`pbk`).
  final String? publicKey;

  /// REALITY short ID (`sid`).
  final String? shortId;

  /// REALITY spider path (`spx`). Xray only.
  final String? spiderX;

  /// REALITY ML-DSA-65 verification key (`pqv`). Xray only.
  final String? mldsa65Verify;

  /// Whether TLS or REALITY is on.
  bool get enabled => security != TlsSecurity.none;

  /// A copy with some fields replaced.
  TlsSettings copyWith({
    TlsSecurity? security,
    String? serverName,
    List<String>? alpn,
    String? fingerprint,
    bool? insecure,
    String? ech,
    String? pinnedCertSha256,
  }) => TlsSettings(
    security: security ?? this.security,
    serverName: serverName ?? this.serverName,
    alpn: alpn ?? this.alpn,
    fingerprint: fingerprint ?? this.fingerprint,
    insecure: insecure ?? this.insecure,
    ech: ech ?? this.ech,
    pinnedCertSha256: pinnedCertSha256 ?? this.pinnedCertSha256,
    verifyNames: verifyNames,
    publicKey: publicKey,
    shortId: shortId,
    spiderX: spiderX,
    mldsa65Verify: mldsa65Verify,
  );

  /// Restores settings written by [toJson].
  factory TlsSettings.fromJson(Map<String, dynamic> json) => TlsSettings(
    security: enumByName(
      TlsSecurity.values,
      json['security'],
      TlsSecurity.none,
    ),
    serverName: json['serverName'] as String?,
    alpn: [...?(json['alpn'] as List?)?.cast<String>()],
    fingerprint: json['fingerprint'] as String?,
    insecure: json['insecure'] == true,
    ech: json['ech'] as String?,
    pinnedCertSha256: json['pinnedCertSha256'] as String?,
    verifyNames: json['verifyNames'] as String?,
    publicKey: json['publicKey'] as String?,
    shortId: json['shortId'] as String?,
    spiderX: json['spiderX'] as String?,
    mldsa65Verify: json['mldsa65Verify'] as String?,
  );

  /// JSON form without the unset fields.
  Map<String, dynamic> toJson() => withoutNulls({
    'security': security.name,
    'serverName': serverName,
    'alpn': alpn.isEmpty ? null : alpn,
    'fingerprint': fingerprint,
    'insecure': insecure ? true : null,
    'ech': ech,
    'pinnedCertSha256': pinnedCertSha256,
    'verifyNames': verifyNames,
    'publicKey': publicKey,
    'shortId': shortId,
    'spiderX': spiderX,
    'mldsa65Verify': mldsa65Verify,
  });
}
