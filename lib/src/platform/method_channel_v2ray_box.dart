import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/app_info.dart';
import '../models/core_engine.dart';
import '../models/core_info.dart';
import '../models/platform_setup.dart';
import '../models/start_request.dart';
import '../models/total_traffic.dart';
import '../models/v2ray_box_exception.dart';
import '../models/vpn_event.dart';
import '../models/vpn_stats.dart';
import '../models/vpn_status.dart';
import 'v2ray_box_platform.dart';

/// [V2rayBoxPlatform] over platform channels (Android and iOS).
///
/// Method names, argument shapes and event payloads are specified in
/// `doc/dev/CONTRACT.md`.
class MethodChannelV2rayBox extends V2rayBoxPlatform {
  @visibleForTesting
  final methodChannel = const MethodChannel('v2ray_box');

  static const _status = EventChannel('v2ray_box/status');
  static const _stats = EventChannel('v2ray_box/stats');
  static const _alerts = EventChannel('v2ray_box/alerts');
  static const _logs = EventChannel('v2ray_box/logs');

  Future<T?> _invoke<T>(String method, [Object? arguments]) async {
    try {
      return await methodChannel.invokeMethod<T>(method, arguments);
    } on PlatformException catch (e) {
      throw V2rayBoxException(e.code, e.message);
    } on MissingPluginException {
      throw V2rayBoxException(V2rayBoxErrorCode.unsupported, method);
    }
  }

  static Stream<Map<Object?, Object?>> _events(EventChannel channel) => channel
      .receiveBroadcastStream()
      .where((event) => event is Map)
      .cast<Map<Object?, Object?>>();

  @override
  Future<void> setup(PlatformSetup setup) => _invoke('setup', setup.toMap());

  @override
  Future<void> start(StartRequest request) => _invoke('start', request.toMap());

  @override
  Future<void> stop() => _invoke('stop');

  @override
  Future<VpnStatus> getStatus() async =>
      VpnStatus.fromString(await _invoke<String>('get_status'));

  @override
  Future<String?> getSession() => _invoke<String>('get_session');

  @override
  Future<bool> checkVpnPermission() async =>
      await _invoke<bool>('check_vpn_permission') ?? false;

  @override
  Future<bool> requestVpnPermission() async =>
      await _invoke<bool>('request_vpn_permission') ?? false;

  @override
  Future<int> startAuxCore(CoreEngine engine, String config) async {
    final handle = await _invoke<int>('start_aux', {
      'engine': engine.value,
      'config': config,
    });
    return handle ?? 0;
  }

  @override
  Future<void> stopAuxCore(int handle) =>
      _invoke('stop_aux', {'handle': handle});

  @override
  Future<String> validateConfig(CoreEngine engine, String config) async =>
      await _invoke<String>('validate_config', {
        'engine': engine.value,
        'config': config,
      }) ??
      '';

  @override
  Future<CoreInfo> getCoreInfo() async => CoreInfo.fromMap(
    await _invoke<Map<Object?, Object?>>('get_core_info') ?? const {},
  );

  @override
  Future<String> getDataDirectory() async =>
      await _invoke<String>('get_data_dir') ?? '';

  @override
  Future<List<String>> getSystemDnsServers() async =>
      (await _invoke<List<Object?>>('get_system_dns') ?? const [])
          .map((e) => e.toString())
          .toList();

  @override
  Future<TotalTraffic> getTotalTraffic() async => TotalTraffic.fromJson(
    Map<String, dynamic>.from(
      await _invoke<Map<Object?, Object?>>('get_total_traffic') ?? const {},
    ),
  );

  @override
  Future<void> resetTotalTraffic() => _invoke('reset_total_traffic');

  @override
  Future<List<String>> getLogs() async =>
      (await _invoke<List<Object?>>('get_logs') ?? const [])
          .map((e) => e.toString())
          .toList();

  @override
  Future<void> clearLogs() => _invoke('clear_logs');

  @override
  Future<List<AppInfo>> getInstalledApps() async =>
      (await _invoke<List<Object?>>('get_installed_packages') ?? const [])
          .whereType<Map<Object?, Object?>>()
          .map((e) => AppInfo.fromJson(Map<String, dynamic>.from(e)))
          .toList();

  @override
  Future<String?> getAppIcon(String packageName) =>
      _invoke<String>('get_package_icon', {'packageName': packageName});

  @override
  Future<String?> readSetting(String key) =>
      _invoke<String>('read_setting', {'key': key});

  @override
  Future<void> writeSetting(String key, String? value) =>
      _invoke('write_setting', {'key': key, 'value': value});

  @override
  Stream<VpnStatus> watchStatus() => _events(
    _status,
  ).map((event) => VpnStatus.fromString(event['status']?.toString()));

  @override
  Stream<VpnStats> watchStats() => _events(
    _stats,
  ).map((event) => VpnStats.fromJson(Map<String, dynamic>.from(event)));

  @override
  Stream<VpnAlert> watchAlerts() => _events(_alerts).map(VpnAlert.fromMap);

  @override
  Stream<LogEntry> watchLogs() => _events(_logs).map(LogEntry.fromMap);
}
