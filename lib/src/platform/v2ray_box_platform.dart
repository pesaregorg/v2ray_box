import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import '../models/app_info.dart';
import '../models/core_engine.dart';
import '../models/core_info.dart';
import '../models/platform_setup.dart';
import '../models/start_request.dart';
import '../models/total_traffic.dart';
import '../models/vpn_event.dart';
import '../models/vpn_stats.dart';
import '../models/vpn_status.dart';
import 'method_channel_v2ray_box.dart';

/// The boundary between the Dart layer and a platform.
///
/// The Dart layer parses share links, builds core configurations and measures
/// delays. A platform only runs cores, owns the tunnel and reports status,
/// traffic and logs. `doc/dev/CONTRACT.md` is the normative description.
///
/// Every method throws `V2rayBoxException` on failure.
abstract class V2rayBoxPlatform extends PlatformInterface {
  V2rayBoxPlatform() : super(token: _token);

  static final Object _token = Object();

  static V2rayBoxPlatform _instance = MethodChannelV2rayBox();

  /// Android and iOS use [MethodChannelV2rayBox]; desktop platforms register
  /// their own implementation.
  static V2rayBoxPlatform get instance => _instance;

  static set instance(V2rayBoxPlatform instance) {
    PlatformInterface.verifyToken(instance, _token);
    _instance = instance;
  }

  /// Prepares the platform and applies [setup]. Safe to call repeatedly; later
  /// calls update the options.
  Future<void> setup(PlatformSetup setup);

  /// Starts a connection, replacing a running one. Completes once the start
  /// was accepted; progress and failures arrive on [watchStatus] and
  /// [watchAlerts].
  Future<void> start(StartRequest request);

  Future<void> stop();

  Future<VpnStatus> getStatus();

  /// The [StartRequest.session] of the running connection, or of the last one.
  Future<String?> getSession();

  Future<bool> checkVpnPermission();

  Future<bool> requestVpnPermission();

  /// Starts a second, independent core instance that never touches the tunnel
  /// and only opens the loopback inbounds named in [config]. At most one runs
  /// at a time. Returns a handle for [stopAuxCore].
  Future<int> startAuxCore(CoreEngine engine, String config);

  Future<void> stopAuxCore(int handle);

  /// Asks the core to check [config]. Returns an empty string when valid,
  /// otherwise the core's error text.
  Future<String> validateConfig(CoreEngine engine, String config);

  Future<CoreInfo> getCoreInfo();

  /// A private, writable directory that both the app and the running core can
  /// read. Geo assets live in it; sing-box uses `<dir>/singbox` as its working
  /// directory.
  Future<String> getDataDirectory();

  /// DNS servers of the active physical network; empty when unknown.
  Future<List<String>> getSystemDnsServers();

  Future<TotalTraffic> getTotalTraffic();

  Future<void> resetTotalTraffic();

  /// The most recent log lines, oldest first.
  Future<List<String>> getLogs();

  Future<void> clearLogs();

  /// Android only; empty elsewhere.
  Future<List<AppInfo>> getInstalledApps();

  /// Android only: the app icon as base64-encoded PNG.
  Future<String?> getAppIcon(String packageName);

  /// Small private key-value store that survives restarts.
  Future<String?> readSetting(String key);

  /// Writes [value] under [key]; null removes it.
  Future<void> writeSetting(String key, String? value);

  /// Emits the current status on listen, then every change.
  Stream<VpnStatus> watchStatus();

  /// Emits about once per second while connected.
  Stream<VpnStats> watchStats();

  Stream<VpnAlert> watchAlerts();

  Stream<LogEntry> watchLogs();
}
