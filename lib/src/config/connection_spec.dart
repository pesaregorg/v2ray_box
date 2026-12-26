import 'package:flutter/foundation.dart';

import '../models/core_engine.dart';
import '../models/vpn_status.dart';
import '../profile/json_values.dart';
import '../profile/proxy_profile.dart';
import 'config_options.dart';
import 'outbound_group_type.dart';

/// Every input of a generated configuration.
///
/// The builders are pure functions of this object. It is also what the
/// session text stores, so a restarted app can rebuild the running
/// configuration exactly.
class ConnectionSpec {
  const ConnectionSpec({
    required this.engine,
    required this.mode,
    required this.platform,
    this.name = '',
    this.profiles = const [],
    this.rawConfig,
    this.group = OutboundGroupType.urlTest,
    this.options = const ConfigOptions(),
    this.socksPort = 2080,
    this.httpPort = 2081,
    this.statsPort = 9090,
    this.secret = '',
    this.dataDirectory = '',
  });

  final CoreEngine engine;
  final VpnMode mode;
  final TargetPlatform platform;
  final String name;

  /// Empty when [rawConfig] is set.
  final List<ProxyProfile> profiles;

  /// A complete core configuration supplied by the app.
  final String? rawConfig;

  final OutboundGroupType group;
  final ConfigOptions options;

  /// Resolved local ports; unlike in [options], never 0.
  final int socksPort;
  final int httpPort;
  final int statsPort;

  /// Clash API secret.
  final String secret;

  final String dataDirectory;

  bool get isVpn => mode == VpnMode.vpn;
  bool get isAndroid => platform == TargetPlatform.android;
  bool get isIos => platform == TargetPlatform.iOS;
  bool get isDesktop => !isAndroid && !isIos;

  /// Whether several profiles share the `proxy` tag.
  bool get isGroup => profiles.length > 1;

  /// Tags of the profiles' outbounds, in order.
  List<String> get memberTags => isGroup
      ? [for (var i = 1; i <= profiles.length; i++) 'proxy-$i']
      : const ['proxy'];

  factory ConnectionSpec.fromJson(Map<String, dynamic> json) => ConnectionSpec(
    engine: CoreEngine.fromString(json['engine'] as String?),
    mode: VpnMode.fromString(json['mode'] as String?),
    platform: enumByName(
      TargetPlatform.values,
      json['platform'],
      defaultTargetPlatform,
    ),
    name: json['name'] as String? ?? '',
    profiles: [
      for (final p in json['profiles'] as List? ?? const [])
        ProxyProfile.fromJson(Map<String, dynamic>.from(p as Map)),
    ],
    rawConfig: json['rawConfig'] as String?,
    group: enumByName(
      OutboundGroupType.values,
      json['group'],
      OutboundGroupType.urlTest,
    ),
    options: ConfigOptions.fromJson(
      Map<String, dynamic>.from(json['options'] as Map? ?? const {}),
    ),
    socksPort: json['socksPort'] as int? ?? 0,
    httpPort: json['httpPort'] as int? ?? 0,
    statsPort: json['statsPort'] as int? ?? 0,
    secret: json['secret'] as String? ?? '',
    dataDirectory: json['dataDirectory'] as String? ?? '',
  );

  Map<String, dynamic> toJson() => withoutNulls({
    'engine': engine.value,
    'mode': mode.value,
    'platform': platform.name,
    'name': name,
    'profiles': [for (final p in profiles) p.toJson()],
    'rawConfig': rawConfig,
    'group': group.name,
    'options': options.toJson(),
    'socksPort': socksPort,
    'httpPort': httpPort,
    'statsPort': statsPort,
    'secret': secret,
    'dataDirectory': dataDirectory,
  });
}
