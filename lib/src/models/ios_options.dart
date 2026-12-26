/// iOS-specific behaviour.
///
/// Every field is optional: the native side finds the packet tunnel extensions
/// embedded in the app by the `V2rayBoxEngine` key of their `Info.plist`, and
/// the App Group by the `V2rayBoxAppGroup` key of the app's `Info.plist`.
class IosOptions {
  /// Creates iOS options; with none set, everything is found from the app
  /// bundle.
  const IosOptions({
    this.appGroup,
    this.xrayTunnelBundleId,
    this.singboxTunnelBundleId,
    this.vpnDescription,
    this.killSwitch = false,
    this.onDemand = false,
  });

  /// App Group shared by the app and its packet tunnel extensions. When null
  /// the native side reads `V2rayBoxAppGroup` from the app's `Info.plist`.
  final String? appGroup;

  /// Bundle identifier of the packet tunnel extension that links Xray. When
  /// null the embedded extension with `V2rayBoxEngine` = `xray` is used.
  final String? xrayTunnelBundleId;

  /// Bundle identifier of the packet tunnel extension that links sing-box. When
  /// null the embedded extension with `V2rayBoxEngine` = `singbox` is used.
  final String? singboxTunnelBundleId;

  /// Name of the VPN configuration shown in the Settings app; defaults to the
  /// app's display name.
  final String? vpnDescription;

  /// Route all traffic through the tunnel and block it when the tunnel is
  /// down (`includeAllNetworks`). Local networks stay reachable when LAN bypass
  /// is on. Applies to VPN mode, from the next start.
  ///
  /// iOS lifts the block when the user disconnects; combine it with
  /// [onDemand] to come back after a crash or a reboot.
  final bool killSwitch;

  /// Let iOS bring the tunnel back whenever there is traffic, also after a
  /// crash or a reboot, until the app disconnects. Applies to VPN mode, from
  /// the next start.
  final bool onDemand;

  /// The method-channel form of these options.
  Map<String, Object?> toMap() => {
    'appGroup': appGroup,
    'xrayTunnelBundleId': xrayTunnelBundleId,
    'singboxTunnelBundleId': singboxTunnelBundleId,
    'vpnDescription': vpnDescription,
    'killSwitch': killSwitch,
    'onDemand': onDemand,
  };
}
