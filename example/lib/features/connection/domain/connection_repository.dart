import '../../../core/v2ray_box_types.dart';
import '../../profiles/domain/saved_profile.dart';

/// The running connection.
abstract interface class ConnectionRepository {
  /// The status now and after every change.
  Stream<VpnStatus> watchStatus();

  /// Speed and traffic, about once a second while connected.
  Stream<VpnStats> watchStats();

  /// Problems the platform reports by itself, such as a core that failed.
  Stream<VpnAlert> watchAlerts();

  /// Asks for the VPN permission when needed, then connects to [entries]:
  /// a server, a configuration, or several servers as a [group].
  ///
  /// Returns once the start was accepted. What happens next arrives on
  /// [watchStatus] and [watchAlerts].
  Future<void> connect(List<SavedProfile> entries, OutboundGroupType group);

  Future<void> disconnect();

  /// What is running: its servers, its local ports and when it was started.
  /// Also for a connection that was up before the app opened. Null when
  /// nothing is connected.
  Future<ActiveConnection?> active();

  /// Delay through the connection in milliseconds, or [failedDelay].
  Future<int> measureDelay();

  /// Traffic of all connections since the last reset.
  Future<TotalTraffic> totalTraffic();

  Future<void> resetTotalTraffic();

  /// Server groups inside the core; empty with Xray.
  Future<List<OutboundGroup>> groups();

  Future<void> selectMember(String group, String member);

  /// Measures every member of [group].
  Future<void> testGroup(String group);

  /// The configuration that is running, or an empty string.
  Future<String> activeConfig();
}
