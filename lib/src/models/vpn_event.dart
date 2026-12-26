/// A problem reported by the native service, such as a core that failed to
/// start or a revoked VPN permission.
class VpnAlert {
  const VpnAlert({required this.type, this.message});

  /// A stable identifier; see [VpnAlertType] for the known values.
  final String type;

  /// Human-readable detail, usually the core's own error text.
  final String? message;

  factory VpnAlert.fromMap(Map<Object?, Object?> map) => VpnAlert(
    type: map['type']?.toString() ?? VpnAlertType.unknown,
    message: map['message'] as String?,
  );

  @override
  String toString() => 'VpnAlert($type${message == null ? '' : ': $message'})';
}

/// Alert identifiers shared by every platform.
abstract final class VpnAlertType {
  static const unknown = 'unknown';

  /// The user has not granted, or has revoked, the VPN permission.
  static const permissionDenied = 'permission_denied';

  /// The selected core is not bundled with the app.
  static const coreMissing = 'core_missing';

  /// The core rejected the configuration.
  static const invalidConfig = 'invalid_config';

  /// The core or the tunnel failed to start.
  static const startFailed = 'start_failed';

  /// The core stopped on its own while connected.
  static const coreCrashed = 'core_crashed';

  /// Another VPN app took over the tunnel.
  static const revoked = 'revoked';

  /// Elevation was refused (desktop TUN mode).
  static const elevationDenied = 'elevation_denied';
}

/// One line of core or service log output.
class LogEntry {
  const LogEntry(this.message, {this.cleared = false});

  final String message;

  /// True for the marker event sent after the log buffer was cleared.
  final bool cleared;

  factory LogEntry.fromMap(Map<Object?, Object?> map) => LogEntry(
    map['message']?.toString() ?? '',
    cleared: map['cleared'] == true,
  );

  @override
  String toString() => message;
}
