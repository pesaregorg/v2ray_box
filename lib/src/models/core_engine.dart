/// The proxy core that runs a connection.
enum CoreEngine {
  /// [Xray-core](https://github.com/XTLS/Xray-core).
  xray,

  /// [sing-box](https://github.com/SagerNet/sing-box).
  singbox;

  /// The value used on the platform channel and in persisted settings.
  String get value => name;

  /// Parses [value]; unknown or null values fall back to [xray].
  static CoreEngine fromString(String? value) {
    final normalized = value?.toLowerCase().replaceAll(RegExp('[-_]'), '');
    return normalized == 'singbox' ? CoreEngine.singbox : CoreEngine.xray;
  }
}
