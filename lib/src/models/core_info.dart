import 'core_engine.dart';

/// Availability and version of one core on the current device.
class CoreStatus {
  const CoreStatus({this.available = false, this.version});

  /// Whether the core binary or library is bundled with the app.
  final bool available;

  /// The core's own version string, when it could be read.
  final String? version;

  factory CoreStatus.fromMap(Map<Object?, Object?>? map) => CoreStatus(
    available: map?['available'] == true,
    version: map?['version'] as String?,
  );

  Map<String, Object?> toMap() => {'available': available, 'version': version};
}

/// What the current platform can do, reported by the native side.
class CoreInfo {
  const CoreInfo({
    this.xray = const CoreStatus(),
    this.singbox = const CoreStatus(),
    this.capabilities = const {},
  });

  final CoreStatus xray;
  final CoreStatus singbox;

  /// Capability flags; see [PlatformCapability] for the known names.
  final Set<String> capabilities;

  CoreStatus operator [](CoreEngine engine) =>
      engine == CoreEngine.xray ? xray : singbox;

  bool supports(String capability) => capabilities.contains(capability);

  factory CoreInfo.fromMap(Map<Object?, Object?> map) => CoreInfo(
    xray: CoreStatus.fromMap(map['xray'] as Map<Object?, Object?>?),
    singbox: CoreStatus.fromMap(map['singbox'] as Map<Object?, Object?>?),
    capabilities: {
      for (final c in (map['capabilities'] as List<Object?>? ?? const []))
        c.toString(),
    },
  );

  Map<String, Object?> toMap() => {
    'xray': xray.toMap(),
    'singbox': singbox.toMap(),
    'capabilities': capabilities.toList(),
  };
}

/// Capability names used in [CoreInfo.capabilities].
abstract final class PlatformCapability {
  /// Full-device tunnel (`VpnMode.vpn`).
  static const vpn = 'vpn';

  /// Local proxy only (`VpnMode.proxy`).
  static const proxy = 'proxy';

  /// Per-app proxy lists.
  static const perApp = 'per_app';

  /// The platform can set the operating system proxy.
  static const systemProxy = 'system_proxy';

  /// An auxiliary Xray instance can run beside the main one (real-delay ping).
  static const auxXray = 'aux_xray';

  /// An auxiliary sing-box instance can run beside the main one.
  static const auxSingbox = 'aux_singbox';
}
