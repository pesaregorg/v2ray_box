/// Thrown when the plugin cannot carry out a request.
class V2rayBoxException implements Exception {
  /// Creates an error with one of the [V2rayBoxErrorCode] values.
  const V2rayBoxException(this.code, [this.message]);

  /// A stable identifier; see [V2rayBoxErrorCode].
  final String code;

  /// Detail for a developer or a log, usually the core's or the system's own words.
  final String? message;

  @override
  String toString() =>
      'V2rayBoxException($code${message == null ? '' : ': $message'})';
}

/// Error codes used by [V2rayBoxException] and by native `PlatformException`s.
abstract final class V2rayBoxErrorCode {
  /// The feature does not exist on this platform or with this core.
  static const unsupported = 'unsupported';

  /// The selected core is not bundled with the app.
  static const coreMissing = 'core_missing';

  /// The VPN permission is missing.
  static const permissionDenied = 'permission_denied';

  /// A share link, subscription or core config could not be understood.
  static const invalidConfig = 'invalid_config';

  /// The core or the tunnel failed to start.
  static const startFailed = 'start_failed';

  /// Elevation was refused (desktop TUN mode).
  static const elevationDenied = 'elevation_denied';

  /// A single-slot resource (the auxiliary core) is in use.
  static const busy = 'busy';

  /// A download (subscription, geo asset) failed.
  static const network = 'network';
}
