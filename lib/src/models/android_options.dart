/// Android-specific behaviour.
class AndroidOptions {
  /// Creates Android options. Everything except [askNotificationPermission] is off by default.
  const AndroidOptions({
    this.startOnBoot = false,
    this.quickSettingsTile = false,
    this.askNotificationPermission = true,
  });

  /// Reconnect with the last profile after the device boots.
  ///
  /// Needs the VPN permission from an earlier connection. For a tunnel that is
  /// always up, the system's own "Always-on VPN" setting works as well and does
  /// not need this option.
  final bool startOnBoot;

  /// Offer a Quick Settings tile that toggles the last profile. The user adds
  /// it from the Quick Settings editor.
  final bool quickSettingsTile;

  /// Ask for the notification permission (Android 13 and later) when a
  /// connection starts. Without the permission the connection works, but its
  /// notification is hidden. Set this to false when the app asks by itself.
  final bool askNotificationPermission;

  /// The method-channel form of these options.
  Map<String, Object?> toMap() => {
    'startOnBoot': startOnBoot,
    'quickSettingsTile': quickSettingsTile,
    'askNotificationPermission': askNotificationPermission,
  };
}
