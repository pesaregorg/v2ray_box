/// Behaviour specific to macOS, Windows and Linux.
class DesktopOptions {
  /// Creates options; the defaults suit an app set up with
  /// `dart run v2ray_box:setup`.
  const DesktopOptions({
    this.coreDirectory,
    this.dataDirectory,
    this.elevationPrompt,
  });

  /// Directory that holds the `xray` and `sing-box` executables. When null, or
  /// when an executable is not there, the plugin looks where
  /// `dart run v2ray_box:setup` makes the app bundle them.
  final String? coreDirectory;

  /// Directory for settings, geo assets and core caches. When null a
  /// per-user application directory is used.
  final String? dataDirectory;

  /// macOS: text of the password prompt shown when VPN mode starts. When null
  /// an English sentence with the app's name is used.
  final String? elevationPrompt;

  /// The options as a map, for the platform channel.
  Map<String, Object?> toMap() => {
    'coreDirectory': coreDirectory,
    'dataDirectory': dataDirectory,
    'elevationPrompt': elevationPrompt,
  };
}
