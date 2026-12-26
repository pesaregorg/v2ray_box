/// Behaviour specific to macOS, Windows and Linux.
class DesktopOptions {
  const DesktopOptions({this.coreDirectory, this.dataDirectory});

  /// Directory that holds the `xray` and `sing-box` executables. When null
  /// the plugin looks in the locations described in the guide.
  final String? coreDirectory;

  /// Directory for settings, geo assets and core caches. When null a
  /// per-user application directory is used.
  final String? dataDirectory;

  Map<String, Object?> toMap() => {
    'coreDirectory': coreDirectory,
    'dataDirectory': dataDirectory,
  };
}
