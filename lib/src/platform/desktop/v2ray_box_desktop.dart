import '../../models/app_info.dart';
import '../../models/core_engine.dart';
import '../../models/core_info.dart';
import '../../models/platform_setup.dart';
import '../../models/start_request.dart';
import '../../models/total_traffic.dart';
import '../../models/v2ray_box_exception.dart';
import '../../models/vpn_event.dart';
import '../../models/vpn_stats.dart';
import '../../models/vpn_status.dart';
import '../v2ray_box_platform.dart';

/// [V2rayBoxPlatform] for macOS, Windows and Linux.
///
/// Runs the core executables as child processes from Dart; no native plugin
/// code is involved.
// TODO(desktop): placeholder; see doc/dev/CONTRACT.md, "Desktop".
class V2rayBoxDesktop extends V2rayBoxPlatform {
  /// Called by Flutter's generated plugin registrant.
  static void registerWith() {
    V2rayBoxPlatform.instance = V2rayBoxDesktop();
  }

  Never _todo() => throw const V2rayBoxException(
    V2rayBoxErrorCode.unsupported,
    'desktop support is not implemented yet',
  );

  @override
  Future<void> setup(PlatformSetup setup) async => _todo();

  @override
  Future<void> start(StartRequest request) async => _todo();

  @override
  Future<void> stop() async => _todo();

  @override
  Future<VpnStatus> getStatus() async => VpnStatus.stopped;

  @override
  Future<String?> getSession() async => null;

  @override
  Future<bool> checkVpnPermission() async => true;

  @override
  Future<bool> requestVpnPermission() async => true;

  @override
  Future<int> startAuxCore(CoreEngine engine, String config) async => _todo();

  @override
  Future<void> stopAuxCore(int handle) async => _todo();

  @override
  Future<String> validateConfig(CoreEngine engine, String config) async =>
      _todo();

  @override
  Future<CoreInfo> getCoreInfo() async => const CoreInfo();

  @override
  Future<String> getDataDirectory() async => _todo();

  @override
  Future<List<String>> getSystemDnsServers() async => const [];

  @override
  Future<TotalTraffic> getTotalTraffic() async => const TotalTraffic();

  @override
  Future<void> resetTotalTraffic() async {}

  @override
  Future<List<String>> getLogs() async => const [];

  @override
  Future<void> clearLogs() async {}

  @override
  Future<List<AppInfo>> getInstalledApps() async => const [];

  @override
  Future<String?> getAppIcon(String packageName) async => null;

  @override
  Future<String?> readSetting(String key) async => null;

  @override
  Future<void> writeSetting(String key, String? value) async {}

  @override
  Stream<VpnStatus> watchStatus() => const Stream.empty();

  @override
  Stream<VpnStats> watchStats() => const Stream.empty();

  @override
  Stream<VpnAlert> watchAlerts() => const Stream.empty();

  @override
  Stream<LogEntry> watchLogs() => const Stream.empty();
}
