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

  /// The core that a complete configuration was written for: Xray names the
  /// kind of an inbound or outbound `protocol`, sing-box names it `type`.
  /// Null when [config] has neither.
  static CoreEngine? ofConfig(Map<String, dynamic> config) {
    final nodes = [
      for (final key in ['outbounds', 'inbounds', 'endpoints'])
        ...?(config[key] as List?)?.whereType<Map<Object?, Object?>>(),
    ];
    if (nodes.any((n) => n['protocol'] is String)) return CoreEngine.xray;
    if (nodes.any((n) => n['type'] is String)) return CoreEngine.singbox;
    return null;
  }
}
