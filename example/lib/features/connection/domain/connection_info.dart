import '../../../core/v2ray_box_types.dart';

/// State of the connection as the app shows it.
class ConnectionInfo {
  const ConnectionInfo({
    this.status = VpnStatus.stopped,
    this.active,
    this.needsReconnect = false,
  });

  final VpnStatus status;

  /// What the package says is running. It arrives a moment after [status],
  /// also for a connection that was already up as the app started.
  final ActiveConnection? active;

  /// When the connection was asked for.
  DateTime? get since => active?.startedAt;

  /// Settings changed after the connection started.
  final bool needsReconnect;

  bool get isConnected => status == VpnStatus.started;

  /// Whether there is something to stop.
  bool get isActive =>
      status == VpnStatus.started || status == VpnStatus.starting;

  bool get isBusy =>
      status == VpnStatus.starting || status == VpnStatus.stopping;

  ConnectionInfo changed() =>
      ConnectionInfo(status: status, active: active, needsReconnect: true);
}

/// Speed over the last minute with the latest sample.
class SpeedHistory {
  const SpeedHistory({this.latest = const VpnStats(), this.samples = const []});

  static const length = 60;

  final VpnStats latest;

  /// Oldest first, at most [length].
  final List<VpnStats> samples;

  SpeedHistory add(VpnStats stats) => SpeedHistory(
    latest: stats,
    samples: [...samples.skip(samples.length < length ? 0 : 1), stats],
  );
}
