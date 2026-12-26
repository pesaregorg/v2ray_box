/// Android-specific behaviour.
class AndroidOptions {
  const AndroidOptions({
    this.startOnBoot = false,
    this.quickSettingsTile = false,
  });

  /// Reconnect with the last profile after the device boots.
  final bool startOnBoot;

  /// Offer a Quick Settings tile that toggles the last profile.
  final bool quickSettingsTile;

  Map<String, Object?> toMap() => {
    'startOnBoot': startOnBoot,
    'quickSettingsTile': quickSettingsTile,
  };
}
