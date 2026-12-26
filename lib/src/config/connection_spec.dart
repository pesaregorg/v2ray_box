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
  /// Creates a spec from values that are already settled.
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
    this.startedAt,
  });

  /// The core that runs the connection.
  final CoreEngine engine;

  /// Tunnel or local ports only.
  final VpnMode mode;

  /// The platform the configuration is for, which need not be this one.
  final TargetPlatform platform;

  /// Name shown by the system.
  final String name;

  /// Empty when [rawConfig] is set.
  final List<ProxyProfile> profiles;

  /// A complete core configuration supplied by the app.
  final String? rawConfig;

  /// How one of several [profiles] is picked.
  final OutboundGroupType group;

  /// Options in force for this connection.
  final ConfigOptions options;

  /// Resolved local ports; unlike in [options], never 0.
  final int socksPort;

  /// See [socksPort].
  final int httpPort;

  /// See [socksPort].
  final int statsPort;

  /// Clash API secret.
  final String secret;

  /// Directory of the geo files; empty leaves it to the core.
  final String dataDirectory;

  /// When the app asked for this connection.
  final DateTime? startedAt;

  /// Whether a tunnel is created.
  bool get isVpn => mode == VpnMode.vpn;

  /// Whether [platform] is Android.
  bool get isAndroid => platform == TargetPlatform.android;

  /// Whether [platform] is iOS.
  bool get isIos => platform == TargetPlatform.iOS;

  /// Whether [platform] runs the cores as desktop programs.
  bool get isDesktop => !isAndroid && !isIos;

  /// Whether several profiles share the `proxy` tag.
  bool get isGroup => profiles.length > 1;

  /// Tags of the profiles' outbounds, in order.
  List<String> get memberTags => isGroup
      ? [for (var i = 1; i <= profiles.length; i++) 'proxy-$i']
      : const ['proxy'];

  /// Restores a spec written by [toJson].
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
    startedAt: switch (json['startedAt']) {
      final int micros => DateTime.fromMicrosecondsSinceEpoch(micros),
      _ => null,
    },
  );

  /// JSON form, stored as the session text.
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
    'startedAt': ?startedAt?.microsecondsSinceEpoch,
  });
}
