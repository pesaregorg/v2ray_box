import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../models/app_info.dart';
import '../../models/core_engine.dart';
import '../../models/core_info.dart';
import '../../models/desktop_options.dart';
import '../../models/platform_setup.dart';
import '../../models/start_request.dart';
import '../../models/total_traffic.dart';
import '../../models/v2ray_box_exception.dart';
import '../../models/vpn_event.dart';
import '../../models/vpn_stats.dart';
import '../../models/vpn_status.dart';
import '../v2ray_box_platform.dart';
import 'core_locator.dart';
import 'core_process.dart';
import 'run_directory.dart';
import 'settings_store.dart';
import 'shell.dart';
import 'stats_poller.dart';
import 'system_settings.dart';
import 'win32.dart';

/// [V2rayBoxPlatform] for macOS, Windows and Linux.
///
/// Runs the core executables as child processes from Dart; no native plugin
/// code is involved.
class V2rayBoxDesktop extends V2rayBoxPlatform {
  /// Called by Flutter's generated plugin registrant.
  static void registerWith() {
    V2rayBoxPlatform.instance = V2rayBoxDesktop();
  }

  static const _logLimit = 500;
  static const _startTimeout = Duration(seconds: 60);
  static const _auxLifetime = Duration(seconds: 120);

  /// Replaces the system's way to get administrator rights. Setting it also
  /// makes VPN mode use it when the app is privileged already.
  @visibleForTesting
  Elevator? elevator;

  DesktopOptions _options = const DesktopOptions();
  CoreLocator _locator = CoreLocator();

  // Set by setup().
  String? _dataDirectory;
  SettingsStore? _store;
  RunDirectory? _run;

  VpnStatus _status = VpnStatus.stopped;
  final _statuses = StreamController<VpnStatus>.broadcast();
  final _stats = StreamController<VpnStats>.broadcast();
  final _alerts = StreamController<VpnAlert>.broadcast();
  final _logEntries = StreamController<LogEntry>.broadcast();
  final _logs = <String>[];

  /// Rises with every start and stop. Work that belongs to an older number has
  /// been overtaken and gives up.
  var _epoch = 0;

  /// Bringing cores up and down happens one at a time.
  Future<void> _transition = Future.value();
  Future<void> _settingUp = Future.value();

  CoreProcess? _core;
  AppliedSettings? _systemSettings;
  StatsPoller? _poller;
  Timer? _trafficSaver;
  var _traffic = const TotalTraffic();
  var _trafficChanged = false;

  Future<PipedCore>? _aux;
  var _auxHandle = 0;
  Timer? _auxTimer;

  // -------------------------------------------------------------------- setup

  @override
  Future<void> setup(PlatformSetup setup) =>
      _settingUp = _settingUp.catchError((_) {}).then((_) => _setup(setup));

  Future<void> _setup(PlatformSetup setup) async {
    _options = setup.desktop;
    if (_locator.coreDirectory != _options.coreDirectory) {
      _locator = CoreLocator(coreDirectory: _options.coreDirectory);
    }
    final directory = Directory(
      _options.dataDirectory ?? _defaultDataDirectory(),
    ).absolute.path;
    if (directory == _dataDirectory) return;
    if (_dataDirectory != null && _status != VpnStatus.stopped) {
      throw const V2rayBoxException(
        V2rayBoxErrorCode.busy,
        'The data directory cannot change while connected',
      );
    }
    await Directory('$directory/singbox').create(recursive: true);
    final store = await SettingsStore.open('$directory/settings.json');
    _run = await RunDirectory.open(directory);
    _store = store;
    if (store['traffic'] case final Map<String, dynamic> saved) {
      _traffic = TotalTraffic.fromJson(saved);
    }
    // Xray looks for these in the data directory, where updates go.
    for (final name in ['geoip.dat', 'geosite.dat']) {
      final bundled = _locator.find(name);
      if (bundled == null || File('$directory/$name').existsSync()) continue;
      final part = await File(bundled).copy('$directory/$name.part');
      await part.rename('$directory/$name');
    }
    _dataDirectory = directory;
  }

  /// A directory of this app alone: the plugin serves many apps, and the name
  /// of the executable tells them apart.
  static String _defaultDataDirectory() {
    final environment = Platform.environment;
    final app = Platform.resolvedExecutable
        .split(Platform.pathSeparator)
        .last
        .replaceFirst(RegExp(r'\.exe$'), '');
    final base = switch (Platform.operatingSystem) {
      'macos' => '${environment['HOME']}/Library/Application Support',
      'windows' => environment['LOCALAPPDATA'],
      _ =>
        environment['XDG_DATA_HOME'] ?? '${environment['HOME']}/.local/share',
    };
    return [base, app, 'v2ray_box'].join(Platform.pathSeparator);
  }

  T _ready<T>(T? value) =>
      value ??
      (throw const V2rayBoxException(
        V2rayBoxErrorCode.startFailed,
        'Call initialize first',
      ));

  String _corePath(CoreEngine engine) =>
      _locator.core(engine) ??
      (throw V2rayBoxException(
        V2rayBoxErrorCode.coreMissing,
        'The app does not contain ${executableName(engine)}; run '
        '"dart run v2ray_box:setup ${Platform.operatingSystem}" and build '
        'again',
      ));

  // --------------------------------------------------------------- connection

  @override
  Future<void> start(StartRequest request) async {
    final run = _ready(_run);
    final path = _corePath(request.engine);
    final proxy = request.localProxy;
    if (request.mode == VpnMode.vpn && isSandboxed) {
      throw const V2rayBoxException(
        V2rayBoxErrorCode.unsupported,
        'VPN mode needs administrator rights, which the App Sandbox of macOS '
        'does not allow; use proxy mode or build without the sandbox',
      );
    }
    final wantsSystemProxy =
        request.mode == VpnMode.proxy && proxy.setSystemProxy;
    if (wantsSystemProxy && proxy.username.isNotEmpty) {
      // Connecting without it would look protected while programs go around
      // the proxy.
      throw const V2rayBoxException(
        V2rayBoxErrorCode.unsupported,
        'The system proxy cannot be used when the local ports require a '
        'password: operating systems do not pass it on. Turn off systemProxy '
        'or remove the user name and password',
      );
    }

    final epoch = ++_epoch;
    _setStatus(VpnStatus.starting);
    await _ready(_store).set('session', request.session);
    _enqueue(() async {
      if (epoch != _epoch) return;
      try {
        await _tearDown();
        await _bringUp(request, path, run, epoch, wantsSystemProxy);
        if (epoch == _epoch) _setStatus(VpnStatus.started);
      } on V2rayBoxException catch (e) {
        await _fail(epoch, e.code, e.message);
      } on Object catch (e) {
        await _fail(epoch, VpnAlertType.startFailed, '$e');
      }
    }).ignore();
  }

  @override
  Future<void> stop() {
    final epoch = ++_epoch;
    if (_status != VpnStatus.stopped) _setStatus(VpnStatus.stopping);
    return _enqueue(() async {
      await _tearDown();
      if (epoch == _epoch) _setStatus(VpnStatus.stopped);
    });
  }

  Future<void> _enqueue(Future<void> Function() action) =>
      _transition = _transition.catchError((_) {}).then((_) => action());

  Future<void> _fail(int epoch, String type, String? message) async {
    await _tearDown();
    if (epoch != _epoch) return;
    if (message != null) _log('v2ray_box: $message');
    _setStatus(VpnStatus.stopped);
    _alerts.add(VpnAlert(type: type, message: message));
  }

  Future<void> _bringUp(
    StartRequest request,
    String path,
    RunDirectory run,
    int epoch,
    bool wantsSystemProxy,
  ) async {
    final proxy = request.localProxy;
    final ports = [
      for (final port in {proxy.anySocksPort, proxy.anyHttpPort})
        if (port != 0) port,
      if (request.stats case final stats?)
        ?int.tryParse(stats.address.split(':').last),
    ];
    for (final port in ports) {
      if (await _isOpen(port)) {
        throw V2rayBoxException(
          V2rayBoxErrorCode.startFailed,
          'Port $port is in use by another program',
        );
      }
    }

    // Neither core points macOS at a resolver inside the tunnel.
    final servers = request.tun?.dnsServers ?? const [];
    final dns =
        request.mode == VpnMode.vpn && Platform.isMacOS && servers.isNotEmpty
        ? await macDnsChange(runCommand, servers)
        : null;
    final elevated =
        request.mode == VpnMode.vpn &&
        (elevator != null || !await _isPrivileged(path));

    final CoreProcess core;
    if (elevated) {
      core = await _launchElevated(request, path, run, dns);
    } else {
      await _releaseWorkDirectory();
      core = await PipedCore.start(
        path,
        coreArguments(request.engine, workDirectory: _workDirectory),
        request.config,
        pidFile: run.corePid,
        onLine: _log,
      );
    }
    // From here on _tearDown ends it, whatever goes wrong.
    _core = core;
    if (!elevated && dns != null) {
      _systemSettings = await run.applySettings(dns);
    }

    if (!await _waitUntilOpen(core, ports, () => epoch != _epoch)) {
      if (epoch != _epoch) return;
      if (!core.hasExited) {
        throw const V2rayBoxException(
          V2rayBoxErrorCode.startFailed,
          'The core did not open its ports in time',
        );
      }
      if (core is ElevatedCore && !core.wasLaunched) {
        throw V2rayBoxException(
          V2rayBoxErrorCode.elevationDenied,
          core.refusal,
        );
      }
      throw await _startError(request.engine, core);
    }
    await deleteFile(run.elevated.config);

    if (wantsSystemProxy) await _setSystemProxy(proxy, run);
    if (epoch != _epoch) return;

    if (request.stats case final stats?) _startStats(stats);
    unawaited(
      core.exitCode.then((_) {
        if (_core != core || epoch != _epoch) return;
        final number = ++_epoch;
        _enqueue(
          () => _fail(number, VpnAlertType.coreCrashed, core.lastWords),
        ).ignore();
      }),
    );
  }

  Future<ElevatedCore> _launchElevated(
    StartRequest request,
    String path,
    RunDirectory run,
    SettingsChange? dns,
  ) async {
    final files = run.elevated;
    await deleteFile(files.pid);
    await deleteFile(files.errors);
    await writePrivateFile(files.config, request.config);
    await File(files.log).writeAsString('');
    await File(files.alive).writeAsString('');
    if (dns != null) {
      await writePrivateFile(run.restoreRecord, jsonEncode(dns.restore));
    }
    final command = [
      path,
      ...coreArguments(
        request.engine,
        workDirectory: _workDirectory,
        file: files.config,
      ),
    ];
    final script = Platform.isWindows
        ? windowsElevatedScript(command, files: files, appPid: pid)
        : unixElevatedScript(
            command,
            files: files,
            appPid: pid,
            userId: await _userId(),
            workDirectory: _workDirectory,
            settings: dns ?? const SettingsChange([], []),
            record: run.restoreRecord,
          );
    final prompt =
        _options.elevationPrompt ??
        '${Platform.resolvedExecutable.split('/').last} needs administrator '
            'rights to start the VPN.';
    return ElevatedCore.start(
      script,
      elevator: elevator ?? (script) => elevate(script, prompt: prompt),
      files: files,
      onLine: _log,
    );
  }

  Future<void> _setSystemProxy(LocalProxySpec proxy, RunDirectory run) async {
    final change = isSandboxed
        ? null
        : await systemProxyChange(
            httpPort: proxy.anyHttpPort,
            socksPort: proxy.anySocksPort,
          );
    if (change == null) {
      // The missing `system_proxy` capability told the app beforehand.
      const message =
          'The system proxy cannot be set on this system; programs have to be '
          'pointed at the local ports';
      _log('v2ray_box: $message');
      _alerts.add(const VpnAlert(type: VpnAlertType.unknown, message: message));
      return;
    }
    try {
      _systemSettings = await run.applySettings(change);
    } on ProcessException catch (e) {
      throw V2rayBoxException(
        V2rayBoxErrorCode.startFailed,
        'The system proxy could not be set: ${e.message}',
      );
    }
  }

  /// Ends whatever runs and puts the system's settings back.
  Future<void> _tearDown() async {
    _poller?.stop();
    _poller = null;
    _trafficSaver?.cancel();
    // First the settings: a proxy without its port is worse than none.
    final settings = _systemSettings;
    _systemSettings = null;
    await settings?.restore();
    final core = _core;
    _core = null;
    await core?.stop();
    if (_run case final run?) {
      await deleteFile(run.elevated.config);
      await deleteFile(run.elevated.log);
    }
    await _saveTraffic().catchError((_) {});
  }

  /// Why [core] ended while starting.
  Future<V2rayBoxException> _startError(
    CoreEngine engine,
    CoreProcess core,
  ) async {
    // Xray has an exit code for a bad configuration. sing-box says "start
    // service" when everything before starting went well.
    final accepted = engine == CoreEngine.xray
        ? await core.exitCode != 23
        : core.lastWords.contains('start service');
    var message = core.lastWords;
    if (message.contains('autoSystemDnsToGateway')) {
      message =
          'With Xray, VPN mode needs systemd-resolved on Linux; sing-box does '
          'without. $message';
    }
    return V2rayBoxException(
      accepted
          ? V2rayBoxErrorCode.startFailed
          : V2rayBoxErrorCode.invalidConfig,
      message,
    );
  }

  /// Waits for [ports] to accept connections. False when [core] ended, the
  /// time is up or [cancelled] says so.
  Future<bool> _waitUntilOpen(
    CoreProcess core,
    List<int> ports, [
    bool Function()? cancelled,
  ]) async {
    final clock = Stopwatch()..start();
    var pending = ports;
    while (!core.hasExited && !(cancelled?.call() ?? false)) {
      // The user may take any time to answer the password prompt.
      if (core is ElevatedCore && !core.wasLaunched) clock.reset();
      if (clock.elapsed > _startTimeout) return false;
      pending = [
        for (final port in pending)
          if (!await _isOpen(port)) port,
      ];
      // Without a port to watch, a core that lasts a second has started.
      final settled =
          ports.isNotEmpty || clock.elapsed > const Duration(seconds: 1);
      if (pending.isEmpty &&
          settled &&
          (core is! ElevatedCore || core.wasLaunched)) {
        return !core.hasExited;
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    return false;
  }

  static Future<bool> _isOpen(int port) async {
    try {
      final socket = await Socket.connect(
        InternetAddress.loopbackIPv4,
        port,
        timeout: const Duration(seconds: 1),
      );
      socket.destroy();
      return true;
    } on SocketException {
      return false;
    }
  }

  static Future<int> _userId() async =>
      int.parse('${(await Process.run('id', ['-u'])).stdout}'.trim());

  /// Whether a core started by this app may create a tunnel.
  static Future<bool> _isPrivileged(String corePath) async {
    if (Platform.isWindows) return isAdministrator();
    if (await _userId() == 0) return true;
    if (!Platform.isLinux) return false;
    // Debian keeps the program outside the PATH of an ordinary user.
    for (final getcap in ['getcap', '/usr/sbin/getcap', '/sbin/getcap']) {
      try {
        final result = await Process.run(getcap, [corePath]);
        return '${result.stdout}'.contains('cap_net_admin');
      } on ProcessException {
        // Not there; try the next place.
      }
    }
    return false;
  }

  String get _workDirectory => '${_ready(_dataDirectory)}/singbox';

  /// Removes caches that an elevated core left behind as someone else's; a
  /// core of this user could not open them.
  Future<void> _releaseWorkDirectory() async {
    await for (final file in Directory(_workDirectory).list()) {
      if (file is! File) continue;
      try {
        await (await file.open(mode: FileMode.append)).close();
      } on FileSystemException {
        await deleteFile(file.path);
      }
    }
  }

  void _setStatus(VpnStatus status) {
    if (status == _status) return;
    _status = status;
    _statuses.add(status);
  }

  @override
  Future<VpnStatus> getStatus() async => _status;

  @override
  Future<String?> getSession() async => _ready(_store)['session'] as String?;

  /// Always true: the system asks for a password when a tunnel starts. A
  /// refusal arrives as [VpnAlertType.elevationDenied].
  @override
  Future<bool> checkVpnPermission() async => true;

  @override
  Future<bool> requestVpnPermission() async => true;

  // ----------------------------------------------------------- auxiliary core

  @override
  Future<int> startAuxCore(CoreEngine engine, String config) async {
    final run = _ready(_run);
    final path = _corePath(engine);
    if (_aux != null) {
      throw const V2rayBoxException(
        V2rayBoxErrorCode.busy,
        'An auxiliary core is running',
      );
    }
    final handle = ++_auxHandle;
    // Its own working directory: sing-box locks its cache file.
    final workDirectory = '${run.path}/aux';
    final starting = _aux = () async {
      await Directory(workDirectory).create();
      return PipedCore.start(
        path,
        coreArguments(engine, workDirectory: workDirectory),
        config,
        pidFile: run.auxPid,
      );
    }();
    try {
      final core = await starting;
      if (!await _waitUntilOpen(core, _lastPort(config))) {
        throw core.hasExited
            ? await _startError(engine, core)
            : const V2rayBoxException(
                V2rayBoxErrorCode.startFailed,
                'The core did not open its ports in time',
              );
      }
    } on Object catch (e) {
      await stopAuxCore(handle);
      if (e is V2rayBoxException) rethrow;
      throw V2rayBoxException(V2rayBoxErrorCode.startFailed, '$e');
    }
    _auxTimer = Timer(_auxLifetime, () => stopAuxCore(handle));
    return handle;
  }

  /// The port that the core of [config] opens last.
  static List<int> _lastPort(String config) {
    final Object? json;
    try {
      json = jsonDecode(config);
    } on FormatException catch (e) {
      throw V2rayBoxException(V2rayBoxErrorCode.invalidConfig, e.message);
    }
    if (json case {'inbounds': [..., final Map<String, dynamic> last]}) {
      final port = last['port'] ?? last['listen_port'];
      if (port is int) return [port];
    }
    return const [];
  }

  @override
  Future<void> stopAuxCore(int handle) async {
    final aux = _aux;
    // An old handle: that core has ended already.
    if (aux == null || handle != _auxHandle) return;
    _auxTimer?.cancel();
    try {
      await (await aux).stop();
    } on Object {
      // It never started, and startAuxCore says why.
    } finally {
      _aux = null;
    }
  }

  // -------------------------------------------------------------------- cores

  @override
  Future<String> validateConfig(CoreEngine engine, String config) async {
    final path = _corePath(engine);
    final process = await Process.start(path, switch (engine) {
      CoreEngine.xray => ['run', '-test', '-c', 'stdin:'],
      CoreEngine.singbox => [
        'check',
        '-c',
        'stdin',
        '-D',
        _workDirectory,
        '--disable-color',
      ],
    });
    final output = StringBuffer();
    final read = Future.wait([
      for (final stream in [process.stdout, process.stderr])
        stream
            .transform(const Utf8Decoder(allowMalformed: true))
            .forEach(output.write),
    ]);
    process.stdin.done.ignore();
    try {
      process.stdin.write(config);
      await process.stdin.close();
    } on Object {
      // The core stopped reading; its output says why.
    }
    final code = await process.exitCode;
    await read;
    if (code == 0) return '';
    final text = '$output'.trim();
    // Xray prints its version first.
    final failure = text.indexOf('Failed to start');
    if (failure != -1) return text.substring(failure);
    return text.isEmpty ? 'The core ended with code $code' : text;
  }

  @override
  Future<CoreInfo> getCoreInfo() async {
    final [xray, singbox, ...] = await Future.wait([
      for (final engine in [CoreEngine.xray, CoreEngine.singbox])
        _locator.status(engine),
    ]);
    return CoreInfo(
      xray: xray,
      singbox: singbox,
      capabilities: {
        if (xray.available || singbox.available) ...{
          PlatformCapability.proxy,
          if (!isSandboxed) PlatformCapability.vpn,
          if (await canSetSystemProxy()) PlatformCapability.systemProxy,
        },
        if (xray.available) PlatformCapability.auxXray,
        if (singbox.available) PlatformCapability.auxSingbox,
      },
    );
  }

  @override
  Future<String> getDataDirectory() async => _ready(_dataDirectory);

  // ------------------------------------------------------------------ traffic

  void _startStats(StatsSpec spec) {
    _poller = StatsPoller(spec, (stats, sent, received) {
      _traffic = TotalTraffic(
        upload: _traffic.upload + sent,
        download: _traffic.download + received,
      );
      _trafficChanged |= sent + received > 0;
      _stats.add(stats);
    });
    _trafficSaver = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _saveTraffic().ignore(),
    );
  }

  Future<void> _saveTraffic() async {
    if (!_trafficChanged) return;
    _trafficChanged = false;
    await _ready(_store).set('traffic', {
      'upload': _traffic.upload,
      'download': _traffic.download,
    });
  }

  @override
  Future<TotalTraffic> getTotalTraffic() async => _traffic;

  @override
  Future<void> resetTotalTraffic() async {
    _traffic = const TotalTraffic();
    _trafficChanged = true;
    await _saveTraffic();
  }

  // --------------------------------------------------------------------- logs

  void _log(String line) {
    if (_logs.length == _logLimit) _logs.removeAt(0);
    _logs.add(line);
    _logEntries.add(LogEntry(line));
  }

  @override
  Future<List<String>> getLogs() async => List.of(_logs);

  @override
  Future<void> clearLogs() async {
    _logs.clear();
    _logEntries.add(const LogEntry('', cleared: true));
  }

  // ----------------------------------------------------------------- settings

  @override
  Future<String?> readSetting(String key) async =>
      (_ready(_store)['settings'] as Map?)?[key] as String?;

  @override
  Future<void> writeSetting(String key, String? value) {
    final store = _ready(_store);
    final settings = {...?store['settings'] as Map<String, dynamic>?};
    if (value == null) {
      settings.remove(key);
    } else {
      settings[key] = value;
    }
    return store.set('settings', settings);
  }

  // ------------------------------------------------------------- Android only

  @override
  Future<List<AppInfo>> getInstalledApps() async => const [];

  @override
  Future<String?> getAppIcon(String packageName) async => null;

  // ------------------------------------------------------------------ streams

  @override
  Stream<VpnStatus> watchStatus() => Stream.multi((listener) {
    listener.add(_status);
    final changes = _statuses.stream.listen(listener.add);
    listener.onCancel = changes.cancel;
  }, isBroadcast: true);

  @override
  Stream<VpnStats> watchStats() => _stats.stream;

  @override
  Stream<VpnAlert> watchAlerts() => _alerts.stream;

  @override
  Stream<LogEntry> watchLogs() => _logEntries.stream;
}
