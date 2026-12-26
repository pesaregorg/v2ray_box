/// Represents the current status of the VPN service
enum VpnStatus {
  /// No connection.
  stopped,

  /// A connection is being set up.
  starting,

  /// The core is running and traffic can flow.
  started,

  /// The connection is being taken down.
  stopping;

  /// Parses a platform value; anything unknown is [stopped].
  static VpnStatus fromString(String? value) {
    switch (value?.toLowerCase()) {
      case 'stopped':
        return VpnStatus.stopped;
      case 'starting':
        return VpnStatus.starting;
      case 'started':
        return VpnStatus.started;
      case 'stopping':
        return VpnStatus.stopping;
      default:
        return VpnStatus.stopped;
    }
  }
}

/// Represents the VPN connection mode
enum VpnMode {
  /// A system-wide tunnel through a TUN interface.
  vpn,

  /// Local proxy ports only; apps use them by their own proxy setting.
  proxy;

  /// Parses a stored or platform value; anything unknown is [vpn].
  static VpnMode fromString(String? value) {
    switch (value?.toLowerCase()) {
      case 'vpn':
        return VpnMode.vpn;
      case 'proxy':
        return VpnMode.proxy;
      default:
        return VpnMode.vpn;
    }
  }

  /// The name used on the platform channel and in storage.
  String get value => name;
}

/// Represents the per-app proxy mode
enum PerAppProxyMode {
  /// Every app uses the tunnel.
  off,

  /// Only the listed apps use the tunnel.
  include,

  /// Every app except the listed ones uses the tunnel.
  exclude;

  /// Parses a stored or platform value; anything unknown is [off].
  static PerAppProxyMode fromString(String? value) {
    switch (value?.toLowerCase()) {
      case 'off':
        return PerAppProxyMode.off;
      case 'include':
        return PerAppProxyMode.include;
      case 'exclude':
        return PerAppProxyMode.exclude;
      default:
        return PerAppProxyMode.off;
    }
  }

  /// The name used on the platform channel and in storage.
  String get value => name;
}
