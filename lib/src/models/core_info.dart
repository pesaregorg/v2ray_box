import 'core_engine.dart';

/// Availability and version of one core on the current device.
class CoreStatus {
  /// Creates the state of one core.
  const CoreStatus({this.available = false, this.version});

  /// Whether the core binary or library is bundled with the app.
  final bool available;

  /// The core's own version string, when it could be read.
  final String? version;

  /// Reads the platform's answer; a missing map means the core is absent.
  factory CoreStatus.fromMap(Map<Object?, Object?>? map) => CoreStatus(
    available: map?['available'] == true,
    version: map?['version'] as String?,
  );

  /// The method-channel form of this state.
  Map<String, Object?> toMap() => {'available': available, 'version': version};
}

/// What the current platform can do, reported by the native side.
class CoreInfo {
  /// Creates the description of the cores and the platform.
  const CoreInfo({
    this.xray = const CoreStatus(),
    this.singbox = const CoreStatus(),
    this.capabilities = const {},
  });

  /// Xray-core on this device.
  final CoreStatus xray;

  /// sing-box on this device.
  final CoreStatus singbox;

  /// Capability flags; see [PlatformCapability] for the known names.
  final Set<String> capabilities;

  /// The state of [engine].
  CoreStatus operator [](CoreEngine engine) =>
      engine == CoreEngine.xray ? xray : singbox;

  /// Whether the platform offers [capability], one of the [PlatformCapability] values.
  bool supports(String capability) => capabilities.contains(capability);

  /// Reads the platform's answer.
  factory CoreInfo.fromMap(Map<Object?, Object?> map) => CoreInfo(
    xray: CoreStatus.fromMap(map['xray'] as Map<Object?, Object?>?),
    singbox: CoreStatus.fromMap(map['singbox'] as Map<Object?, Object?>?),
    capabilities: {
      for (final c in (map['capabilities'] as List<Object?>? ?? const []))
        c.toString(),
    },
  );

  /// The method-channel form of this description.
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
