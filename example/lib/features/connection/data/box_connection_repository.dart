import 'package:v2ray_box/v2ray_box.dart';

import '../../profiles/domain/saved_profile.dart';
import '../domain/connection_repository.dart';

/// [ConnectionRepository] over the plugin.
class BoxConnectionRepository implements ConnectionRepository {
  BoxConnectionRepository(this._box);

  final V2rayBox _box;

  @override
  Stream<VpnStatus> watchStatus() => _box.watchStatus();

  @override
  Stream<VpnStats> watchStats() => _box.watchStats();

  @override
  Stream<VpnAlert> watchAlerts() => _box.watchAlerts();

  @override
  Future<void> connect(
    List<SavedProfile> entries,
    OutboundGroupType group,
  ) async {
    // The plugin refuses this too, but its message is for developers.
    if (_box.configOptions.routing.needsGeoData &&
        entries.first is ServerEntry &&
        await _box.getCoreEngine() == CoreEngine.xray &&
        !await _box.geoAssets.isInstalled()) {
      throw const FormatException(
        'Your routing rules need region data. Download it under Settings, '
        'Routing.',
      );
    }
    if (await _box.getServiceMode() == VpnMode.vpn &&
        !await _box.requestVpnPermission()) {
      throw const V2rayBoxException(V2rayBoxErrorCode.permissionDenied);
    }
    switch (entries) {
      case [ConfigEntry(:final name, :final config)]:
        await _box.connectWithJson(config, name: name);
      case [final ServerEntry server]:
        await _box.connectProfile(server.namedProfile);
      default:
        await _box.connectProfiles(
          [for (final e in entries.whereType<ServerEntry>()) e.namedProfile],
          group: group,
          name: '${entries.length} servers',
        );
    }
  }

  @override
  Future<void> disconnect() => _box.disconnect();

  @override
  Future<ActiveConnection?> active() => _box.getActiveConnection();

  @override
  Future<int> measureDelay() => _box.pingConnected();

  @override
  Future<TotalTraffic> totalTraffic() => _box.getTotalTraffic();

  @override
  Future<void> resetTotalTraffic() => _box.resetTotalTraffic();

  @override
  Future<List<OutboundGroup>> groups() => _box.getOutboundGroups();

  @override
  Future<void> selectMember(String group, String member) =>
      _box.selectOutbound(group, member);

  @override
  Future<void> testGroup(String group) => _box.urlTestGroup(group);

  @override
  Future<String> activeConfig() => _box.getActiveConfig();
}
