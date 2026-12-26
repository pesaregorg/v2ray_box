import 'json_values.dart';

/// How the proxy protocol's bytes are carried.
enum TransportType {
  /// Plain TCP (Xray calls it `raw`).
  tcp('tcp'),

  /// HTTP/2. Only sing-box still has it.
  http('http'),

  /// WebSocket.
  ws('ws'),

  /// gRPC.
  grpc('grpc'),

  /// HTTP Upgrade.
  httpUpgrade('httpupgrade'),

  /// XHTTP (SplitHTTP). Xray only.
  xhttp('xhttp'),

  /// mKCP. Xray only.
  kcp('kcp'),

  /// V2Ray QUIC transport. sing-box only.
  quic('quic');

  const TransportType(this.linkName);

  /// The value of the `type` parameter in share links.
  final String linkName;

  /// Parses a `type` value; null for a transport neither core knows.
  static TransportType? tryParse(String? value) =>
      switch (value?.toLowerCase()) {
        null || '' || 'tcp' || 'raw' || 'none' => tcp,
        'h2' || 'http' => http,
        'ws' || 'websocket' => ws,
        'grpc' || 'gun' => grpc,
        'httpupgrade' => httpUpgrade,
        'xhttp' || 'splithttp' => xhttp,
        'kcp' || 'mkcp' => kcp,
        'quic' => quic,
        _ => null,
      };
}

/// Transport layer of a profile.
class TransportSettings {
  /// Creates transport settings; the default is plain TCP.
  const TransportSettings({
    this.type = TransportType.tcp,
    this.host,
    this.path,
    this.headerType,
    this.serviceName,
    this.authority,
    this.mode,
    this.extra,
    this.seed,
    this.mtu,
    this.tti,
    this.finalMask,
  });

  /// Kind of transport.
  final TransportType type;

  /// HTTP `Host`, a comma-separated list where the transport allows several.
  final String? host;

  /// HTTP path.
  final String? path;

  /// `http` for the TCP HTTP header, or an mKCP header type.
  final String? headerType;

  /// gRPC service name.
  final String? serviceName;

  /// gRPC authority.
  final String? authority;

  /// gRPC (`gun`, `multi`) or XHTTP (`auto`, `packet-up`, ...) mode.
  final String? mode;

  /// XHTTP `extra` object as JSON text.
  final String? extra;

  /// mKCP seed.
  final String? seed;

  /// mKCP MTU.
  final int? mtu;

  /// mKCP TTI in milliseconds.
  final int? tti;

  /// Xray `finalmask` object as JSON text (`fm` in share links).
  final String? finalMask;

  /// Restores settings written by [toJson].
  factory TransportSettings.fromJson(Map<String, dynamic> json) =>
      TransportSettings(
        type: enumByName(TransportType.values, json['type'], TransportType.tcp),
        host: json['host'] as String?,
        path: json['path'] as String?,
        headerType: json['headerType'] as String?,
        serviceName: json['serviceName'] as String?,
        authority: json['authority'] as String?,
        mode: json['mode'] as String?,
        extra: json['extra'] as String?,
        seed: json['seed'] as String?,
        mtu: json['mtu'] as int?,
        tti: json['tti'] as int?,
        finalMask: json['finalMask'] as String?,
      );

  /// JSON form without the unset fields.
  Map<String, dynamic> toJson() => withoutNulls({
    'type': type.name,
    'host': host,
    'path': path,
    'headerType': headerType,
    'serviceName': serviceName,
    'authority': authority,
    'mode': mode,
    'extra': extra,
    'seed': seed,
    'mtu': mtu,
    'tti': tti,
    'finalMask': finalMask,
  });
}
