import 'dart:async';
import 'dart:io';

import 'package:v2ray_box/v2ray_box.dart';

import 'cores/cores.dart';

/// A platform that keeps everything in memory.
class FakePlatform extends V2rayBoxPlatform {
  FakePlatform({
    this.dataDirectory = '/data',
    this.coreInfo = const CoreInfo(),
  });

  final String dataDirectory;
  final CoreInfo coreInfo;
  final settings = <String, String>{};
  final setups = <PlatformSetup>[];
  final started = <StartRequest>[];
  VpnStatus status = VpnStatus.stopped;
  String? session;

  @override
  Future<void> setup(PlatformSetup setup) async => setups.add(setup);

  @override
  Future<void> start(StartRequest request) async {
    started.add(request);
    session = request.session;
    status = VpnStatus.started;
  }

  @override
  Future<void> stop() async => status = VpnStatus.stopped;

  @override
  Future<VpnStatus> getStatus() async => status;

  @override
  Future<String?> getSession() async => session;

  @override
  Future<bool> checkVpnPermission() async => true;

  @override
  Future<bool> requestVpnPermission() async => true;

  @override
  Future<int> startAuxCore(CoreEngine engine, String config) async =>
      throw const V2rayBoxException(V2rayBoxErrorCode.unsupported);

  @override
  Future<void> stopAuxCore(int handle) async {}

  @override
  Future<String> validateConfig(CoreEngine engine, String config) async =>
      'checked by ${engine.value}';

  @override
  Future<CoreInfo> getCoreInfo() async => coreInfo;

  @override
  Future<String> getDataDirectory() async => dataDirectory;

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
  Future<String?> readSetting(String key) async => settings[key];

  @override
  Future<void> writeSetting(String key, String? value) async =>
      value == null ? settings.remove(key) : settings[key] = value;

  @override
  Stream<VpnStatus> watchStatus() => Stream.value(status);

  @override
  Stream<VpnStats> watchStats() => const Stream.empty();

  @override
  Stream<VpnAlert> watchAlerts() => const Stream.empty();

  @override
  Stream<LogEntry> watchLogs() => const Stream.empty();
}

/// Runs the core executables the way a real platform does: one main instance
/// and one auxiliary slot.
class SpawningPlatform extends FakePlatform {
  SpawningPlatform({
    super.dataDirectory,
    Set<String> capabilities = const {
      PlatformCapability.auxXray,
      PlatformCapability.auxSingbox,
    },
  }) : super(coreInfo: CoreInfo(capabilities: capabilities));

  RunningCore? main;
  RunningCore? _aux;
  var auxStarts = 0;
  var _handle = 0;

  @override
  Future<void> start(StartRequest request) async {
    await main?.stop();
    main = await RunningCore.start(
      request.engine,
      request.config,
      waitFor: [request.localProxy.anyHttpPort],
    );
    await super.start(request);
  }

  @override
  Future<void> stop() async {
    await main?.stop();
    main = null;
    await super.stop();
  }

  @override
  Future<int> startAuxCore(CoreEngine engine, String config) async {
    if (_aux != null) throw const V2rayBoxException(V2rayBoxErrorCode.busy);
    auxStarts++;
    final complaint = await checkConfig(engine, config);
    if (complaint.isNotEmpty) {
      throw V2rayBoxException(V2rayBoxErrorCode.invalidConfig, complaint);
    }
    _aux = await RunningCore.start(engine, config);
    return ++_handle;
  }

  @override
  Future<void> stopAuxCore(int handle) async {
    if (handle != _handle) throw StateError('wrong handle');
    final aux = _aux;
    await aux?.stop();
    _aux = null;
  }

  bool get auxRunning => _aux != null;

  @override
  Future<String> validateConfig(CoreEngine engine, String config) =>
      checkConfig(engine, config);
}

/// A loopback web server that answers with [respond].
Future<HttpServer> serve(void Function(HttpRequest request) respond) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((request) {
    respond(request);
    unawaited(request.response.close());
  });
  return server;
}
