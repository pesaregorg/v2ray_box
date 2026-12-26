import '../../../core/v2ray_box_types.dart';

/// Colours of the app.
enum AppAppearance { system, light, dark }

/// Everything on the Settings screen except the per-app lists.
class AppSettings {
  const AppSettings({
    this.engine = CoreEngine.xray,
    this.mode = VpnMode.vpn,
    this.options = const ConfigOptions(),
    this.app = const AppPreferences(),
  });

  /// Core for the next connection.
  final CoreEngine engine;

  /// Tunnel for the whole device, or local ports only.
  final VpnMode mode;

  /// Options of the generated configuration.
  final ConfigOptions options;

  /// What the app itself has to remember.
  final AppPreferences app;

  AppSettings copyWith({
    CoreEngine? engine,
    VpnMode? mode,
    ConfigOptions? options,
    AppPreferences? app,
  }) => AppSettings(
    engine: engine ?? this.engine,
    mode: mode ?? this.mode,
    options: options ?? this.options,
    app: app ?? this.app,
  );
}

/// Settings the plugin does not store: it takes the first five as arguments of
/// `initialize`, and does not know the others.
class AppPreferences {
  const AppPreferences({
    this.startOnBoot = false,
    this.quickSettingsTile = false,
    this.speedInNotification = true,
    this.killSwitch = false,
    this.onDemand = false,
    this.subscriptionsThroughProxy = false,
    this.appearance = AppAppearance.system,
  });

  factory AppPreferences.fromJson(Map<String, dynamic> json) => AppPreferences(
    startOnBoot: json['startOnBoot'] as bool? ?? false,
    quickSettingsTile: json['quickSettingsTile'] as bool? ?? false,
    speedInNotification: json['speedInNotification'] as bool? ?? true,
    killSwitch: json['killSwitch'] as bool? ?? false,
    onDemand: json['onDemand'] as bool? ?? false,
    subscriptionsThroughProxy:
        json['subscriptionsThroughProxy'] as bool? ?? false,
    appearance: AppAppearance.values.byName(
      json['appearance'] as String? ?? 'system',
    ),
  );

  /// Android: connect again after the device started.
  final bool startOnBoot;

  /// Android: offer the Quick Settings tile.
  final bool quickSettingsTile;

  /// Android: show the speed in the notification.
  final bool speedInNotification;

  /// iOS: block traffic while the tunnel is down.
  final bool killSwitch;

  /// iOS: let the system bring the tunnel back.
  final bool onDemand;

  /// Download subscriptions through the running connection.
  final bool subscriptionsThroughProxy;

  final AppAppearance appearance;

  AppPreferences copyWith({
    bool? startOnBoot,
    bool? quickSettingsTile,
    bool? speedInNotification,
    bool? killSwitch,
    bool? onDemand,
    bool? subscriptionsThroughProxy,
    AppAppearance? appearance,
  }) => AppPreferences(
    startOnBoot: startOnBoot ?? this.startOnBoot,
    quickSettingsTile: quickSettingsTile ?? this.quickSettingsTile,
    speedInNotification: speedInNotification ?? this.speedInNotification,
    killSwitch: killSwitch ?? this.killSwitch,
    onDemand: onDemand ?? this.onDemand,
    subscriptionsThroughProxy:
        subscriptionsThroughProxy ?? this.subscriptionsThroughProxy,
    appearance: appearance ?? this.appearance,
  );

  Map<String, dynamic> toJson() => {
    'startOnBoot': startOnBoot,
    'quickSettingsTile': quickSettingsTile,
    'speedInNotification': speedInNotification,
    'killSwitch': killSwitch,
    'onDemand': onDemand,
    'subscriptionsThroughProxy': subscriptionsThroughProxy,
    'appearance': appearance.name,
  };
}

/// Which apps use the tunnel. Include and exclude keep a list each.
class PerAppSettings {
  const PerAppSettings({
    this.mode = PerAppProxyMode.off,
    this.included = const {},
    this.excluded = const {},
  });

  final PerAppProxyMode mode;
  final Set<String> included;
  final Set<String> excluded;

  /// The list of the current mode; empty when the feature is off.
  Set<String> get packages => switch (mode) {
    PerAppProxyMode.off => const {},
    PerAppProxyMode.include => included,
    PerAppProxyMode.exclude => excluded,
  };

  PerAppSettings withMode(PerAppProxyMode mode) =>
      PerAppSettings(mode: mode, included: included, excluded: excluded);

  /// Adds [package] to the list of the current mode, or takes it out.
  PerAppSettings toggled(String package) {
    Set<String> flip(Set<String> set) =>
        set.contains(package) ? ({...set}..remove(package)) : {...set, package};
    return PerAppSettings(
      mode: mode,
      included: mode == PerAppProxyMode.include ? flip(included) : included,
      excluded: mode == PerAppProxyMode.exclude ? flip(excluded) : excluded,
    );
  }
}
