import '../config/outbound_group_type.dart';
import '../profile/proxy_profile.dart';
import 'core_engine.dart';
import 'start_request.dart';
import 'vpn_status.dart';

/// What the running connection was started with; see
/// `V2rayBox.getActiveConnection`.
class ActiveConnection {
  /// Creates the description of a running connection.
  const ActiveConnection({
    required this.engine,
    required this.mode,
    required this.name,
    required this.profiles,
    required this.group,
    required this.localProxy,
    this.startedAt,
  });

  /// The core that runs it.
  final CoreEngine engine;

  /// Tunnel or local ports only.
  final VpnMode mode;

  /// The name it was started with.
  final String name;

  /// Its servers in the order given. Empty when it runs a complete
  /// configuration (`connectWithJson`).
  final List<ProxyProfile> profiles;

  /// How one of several [profiles] is picked.
  final OutboundGroupType group;

  /// The local ports that are open. For a port that the options set to 0, this
  /// is the number that was chosen.
  final LocalProxySpec localProxy;

  /// When the app asked for the connection; null when that is not known.
  final DateTime? startedAt;
}
