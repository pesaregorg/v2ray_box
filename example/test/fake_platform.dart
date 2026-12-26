import 'dart:async';

import 'package:v2ray_box/v2ray_box.dart';

/// A device in memory, below the real `V2rayBox`: the app, its repositories and
/// the package's Dart code all run in the tests.
class FakePlatform extends V2rayBoxPlatform {
  FakePlatform({
    this.capabilities = const {
      PlatformCapability.vpn,
      PlatformCapability.proxy,
      PlatformCapability.perApp,
    },
    this.unsupported = false,
  });

  final Set<String> capabilities;

  /// Behaves like a platform without an implementation.
  final bool unsupported;

  final settings = <String, String>{};
  final setups = <PlatformSetup>[];
  final started = <StartRequest>[];
  var permission = true;
  V2rayBoxException? startFailure;
  List<String> logs = [];

  var _status = VpnStatus.stopped;
  final _statuses = StreamController<VpnStatus>.broadcast();
  final stats = StreamController<VpnStats>.broadcast();
  final alerts = StreamController<VpnAlert>.broadcast();
  final logEntries = StreamController<LogEntry>.broadcast();

  void emit(VpnStatus status) => _statuses.add(_status = status);

  void _check() {
    if (unsupported) {
      throw const V2rayBoxException(
        V2rayBoxErrorCode.unsupported,
        'not on this platform',
      );
    }
  }

  @override
  Future<void> setup(PlatformSetup setup) async {
    _check();
    setups.add(setup);
  }

  @override
  Future<void> start(StartRequest request) async {
    _check();
    if (startFailure case final failure?) throw failure;
    started.add(request);
    emit(VpnStatus.starting);
    emit(VpnStatus.started);
  }

  @override
  Future<void> stop() async {
    _check();
    emit(VpnStatus.stopped);
  }

  @override
  Future<VpnStatus> getStatus() async => _status;

  @override
  Future<String?> getSession() async => started.lastOrNull?.session;

  @override
  Future<bool> checkVpnPermission() async => permission;

  @override
  Future<bool> requestVpnPermission() async => permission;

  @override
  Future<int> startAuxCore(CoreEngine engine, String config) async =>
      throw const V2rayBoxException(V2rayBoxErrorCode.unsupported);

  @override
  Future<void> stopAuxCore(int handle) async {}

  @override
  Future<String> validateConfig(CoreEngine engine, String config) async => '';

  @override
  Future<CoreInfo> getCoreInfo() async {
    _check();
    return CoreInfo(
      xray: const CoreStatus(available: true, version: '26.12.22'),
      singbox: const CoreStatus(available: true, version: '1.14.11'),
      capabilities: capabilities,
    );
  }

  @override
  Future<String> getDataDirectory() async => '/nowhere';

  @override
  Future<TotalTraffic> getTotalTraffic() async =>
      const TotalTraffic(upload: 2048, download: 5 << 20);

  @override
  Future<void> resetTotalTraffic() async {}

  @override
  Future<List<String>> getLogs() async => logs;

  @override
  Future<void> clearLogs() async =>
      logEntries.add(const LogEntry('', cleared: true));

  @override
  Future<List<AppInfo>> getInstalledApps() async => [
    AppInfo(packageName: 'org.b', name: 'Browser', isSystemApp: false),
    AppInfo(packageName: 'org.a', name: 'Atlas', isSystemApp: false),
    AppInfo(packageName: 'org.s', name: 'System thing', isSystemApp: true),
  ];

  @override
  Future<String?> getAppIcon(String packageName) async => null;

  @override
  Future<String?> readSetting(String key) async {
    _check();
    return settings[key];
  }

  @override
  Future<void> writeSetting(String key, String? value) async {
    _check();
    value == null ? settings.remove(key) : settings[key] = value;
  }

  // The current value first, then every change, as the contract says.
  @override
  Stream<VpnStatus> watchStatus() => Stream.multi((listener) {
    listener.add(_status);
    final changes = _statuses.stream.listen(listener.add);
    listener.onCancel = changes.cancel;
  });

  @override
  Stream<VpnStats> watchStats() => stats.stream;

  @override
  Stream<VpnAlert> watchAlerts() => alerts.stream;

  @override
  Stream<LogEntry> watchLogs() => logEntries.stream;
}
