/// iOS-specific behaviour.
class IosOptions {
  const IosOptions({
    this.appGroup,
    this.xrayTunnelBundleId,
    this.singboxTunnelBundleId,
    this.vpnDescription,
    this.killSwitch = false,
  });

  /// App Group shared by the app and its packet tunnel extensions. When null
  /// the native side reads it from `Info.plist`.
  final String? appGroup;

  /// Bundle identifier of the packet tunnel extension that links Xray.
  final String? xrayTunnelBundleId;

  /// Bundle identifier of the packet tunnel extension that links sing-box.
  final String? singboxTunnelBundleId;

  /// Name of the VPN configuration shown in the Settings app.
  final String? vpnDescription;

  /// Route all traffic through the tunnel and block it when the tunnel is
  /// down (`includeAllNetworks`).
  final bool killSwitch;

  Map<String, Object?> toMap() => {
    'appGroup': appGroup,
    'xrayTunnelBundleId': xrayTunnelBundleId,
    'singboxTunnelBundleId': singboxTunnelBundleId,
    'vpnDescription': vpnDescription,
    'killSwitch': killSwitch,
  };
}
