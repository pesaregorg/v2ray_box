import 'dart:convert';

import '../../../core/v2ray_box_types.dart';

/// Delay of a server that did not answer.
const failedDelay = -1;

/// An entry of the user's list: a server ([ServerEntry]) or a complete core
/// configuration ([ConfigEntry]).
///
/// The package keeps no list. Identity, the user's own name, the origin and the
/// last delay are the app's business and live here.
sealed class SavedProfile {
  const SavedProfile({required this.id});

  factory SavedProfile.fromJson(Map<String, dynamic> json) =>
      json.containsKey('config')
      ? ConfigEntry(
          id: json['id'] as String,
          name: json['name'] as String? ?? '',
          config: json['config'] as String,
        )
      : ServerEntry(
          id: json['id'] as String,
          profile: ProxyProfile.fromJson(
            Map<String, dynamic>.from(json['profile'] as Map),
          ),
          customName: json['customName'] as String?,
          subscriptionId: json['subscriptionId'] as String?,
          detourId: json['detourId'] as String?,
          delay: json['delay'] as int?,
        );

  final String id;

  String get name;

  /// The subscription this entry came from; null for the user's own.
  String? get subscriptionId;

  /// Last delay in milliseconds, [failedDelay], or null when never tested.
  int? get delay;

  /// Why [engine] cannot run this entry, or null when it can.
  String? unsupportedReason(CoreEngine engine);

  SavedProfile renamed(String name);

  Map<String, dynamic> toJson();
}

/// One proxy server.
final class ServerEntry extends SavedProfile {
  const ServerEntry({
    required super.id,
    required this.profile,
    this.customName,
    this.subscriptionId,
    this.detourId,
    this.delay,
  });

  final ProxyProfile profile;

  /// Set when the user renamed the entry; it survives a subscription update.
  final String? customName;

  /// Reach this server through another entry of the list (a proxy chain).
  final String? detourId;

  @override
  final String? subscriptionId;

  @override
  final int? delay;

  @override
  String get name =>
      customName ??
      (profile.name.isEmpty
          ? '${profile.address}:${profile.port}'
          : profile.name);

  /// The profile under the name shown in the app.
  ProxyProfile get namedProfile => profile.copyWith(name: name);

  /// The share link; null for the protocols that have none.
  String? get link {
    try {
      return namedProfile.toLink();
    } on UnsupportedError {
      return null;
    }
  }

  @override
  String? unsupportedReason(CoreEngine engine) =>
      profile.unsupportedReason(engine);

  @override
  ServerEntry renamed(String name) => _copy(customName: name);

  ServerEntry withDelay(int delay) => _copy(delay: delay);

  /// The same entry reached through [id]; null removes the chain.
  ServerEntry withDetour(String? id) => ServerEntry(
    id: this.id,
    profile: profile,
    customName: customName,
    subscriptionId: subscriptionId,
    detourId: id,
    delay: delay,
  );

  /// The entry after a subscription update brought a new [profile].
  ServerEntry withProfile(ProxyProfile profile) => _copy(profile: profile);

  ServerEntry _copy({ProxyProfile? profile, String? customName, int? delay}) =>
      ServerEntry(
        id: id,
        profile: profile ?? this.profile,
        customName: customName ?? this.customName,
        subscriptionId: subscriptionId,
        detourId: detourId,
        delay: delay ?? this.delay,
      );

  @override
  Map<String, dynamic> toJson() => {
    'id': id,
    'profile': profile.toJson(),
    'customName': ?customName,
    'subscriptionId': ?subscriptionId,
    'detourId': ?detourId,
    'delay': ?delay,
  };
}

/// A complete Xray or sing-box configuration, run as it is.
final class ConfigEntry extends SavedProfile {
  const ConfigEntry({
    required super.id,
    required this.name,
    required this.config,
  });

  @override
  final String name;

  /// The JSON text.
  final String config;

  /// The core this was written for; null when the text does not tell.
  CoreEngine? get engine => engineOfConfig(config);

  @override
  String? get subscriptionId => null;

  /// The package tests servers, not whole configurations.
  @override
  int? get delay => null;

  @override
  String? unsupportedReason(CoreEngine engine) =>
      this.engine == null || this.engine == engine
      ? null
      : 'This configuration was written for the other core';

  @override
  ConfigEntry renamed(String name) =>
      ConfigEntry(id: id, name: name, config: config);

  @override
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'config': config};
}

/// Which core a configuration belongs to: Xray calls the kind of an outbound
/// `protocol`, sing-box calls it `type`. Null when [config] shows neither.
CoreEngine? engineOfConfig(String config) {
  try {
    if (jsonDecode(config) case {'outbounds': [final Map outbound, ...]}) {
      if (outbound['protocol'] is String) return CoreEngine.xray;
      if (outbound['type'] is String) return CoreEngine.singbox;
    }
  } on FormatException {
    // Not JSON: no core.
  }
  return null;
}
