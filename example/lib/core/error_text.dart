import 'package:flutter/foundation.dart';

import 'v2ray_box_types.dart';

/// What to tell the user about [error].
String describeError(Object error) {
  if (error is FormatException) return error.message;
  if (error is! V2rayBoxException) return 'Something went wrong: $error';
  final detail = error.message;
  return switch (error.code) {
    V2rayBoxErrorCode.unsupported => _join('Not supported here', detail),
    V2rayBoxErrorCode.coreMissing => _join(
      'This core is not bundled with the app',
      detail,
    ),
    // iOS runs proxy mode in the same extension, so it needs the permission
    // there too.
    V2rayBoxErrorCode.permissionDenied =>
      defaultTargetPlatform == TargetPlatform.iOS
          ? 'The VPN permission was not granted. Connect again to allow it.'
          : 'The VPN permission was not granted. Connect again to allow it, '
                'or switch to proxy mode.',
    V2rayBoxErrorCode.invalidConfig => _join('Invalid configuration', detail),
    V2rayBoxErrorCode.startFailed => _join('Could not start', detail),
    V2rayBoxErrorCode.elevationDenied =>
      'VPN mode needs administrator rights on this computer.',
    V2rayBoxErrorCode.busy =>
      'Another test is still running. Try again in a moment.',
    V2rayBoxErrorCode.network => _join('Download failed', detail),
    _ => detail ?? error.code,
  };
}

/// What to tell the user about a problem the platform reported by itself.
String describeAlert(VpnAlert alert) => switch (alert.type) {
  VpnAlertType.coreCrashed => _join('The core stopped', alert.message),
  VpnAlertType.revoked => 'Another VPN app took over the connection.',
  // The other alert types share their names with the error codes.
  _ => describeError(V2rayBoxException(alert.type, alert.message)),
};

String _join(String text, String? detail) =>
    detail == null || detail.isEmpty ? '$text.' : '$text: $detail';
