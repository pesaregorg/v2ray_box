import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'config/config_builder.dart';
import 'config/config_options.dart';
import 'config/connection_spec.dart';
import 'config/outbound_group_type.dart';
import 'config/raw_config.dart';
import 'geo/geo_assets.dart';
import 'groups/clash_api.dart';
import 'groups/outbound_group.dart';
import 'models/active_connection.dart';
import 'models/android_options.dart';
import 'models/app_info.dart';
import 'models/core_engine.dart';
import 'models/core_info.dart';
import 'models/desktop_options.dart';
import 'models/ios_options.dart';
import 'models/platform_setup.dart';
import 'models/start_request.dart';
import 'models/total_traffic.dart';
import 'models/v2ray_box_exception.dart';
import 'models/vpn_event.dart';
import 'models/vpn_stats.dart';
import 'models/vpn_status.dart';
import 'net/http_fetch.dart';
import 'ping/ping_engine.dart';
import 'ping/ping_result.dart';
import 'platform/v2ray_box_platform.dart';
import 'profile/proxy_profile.dart';
import 'subscription/subscription.dart';

/// VPN and proxy connections on top of Xray-core and sing-box.
///
/// Call [initialize] once, then connect:
///
/// ```dart
/// final box = V2rayBox();
/// await box.initialize();
/// await box.connect('vless://...');
/// ```
///
/// Methods that act throw [V2rayBoxException] when they fail.
class V2rayBox {
  /// Returns the one instance; the same object as [instance].
  factory V2rayBox() => instance;

  V2rayBox._(this._platform);

  /// An instance on [platform], for tests.
  @visibleForTesting
  V2rayBox.forPlatform(V2rayBoxPlatform platform) : this._(platform);

  /// The one instance.
  static final V2rayBox instance = V2rayBox._(V2rayBoxPlatform.instance);

  final V2rayBoxPlatform _platform;
  late final PingEngine _pingEngine = PingEngine(_platform);
  final _pingResults = StreamController<PingResult>.broadcast();

  PlatformSetup _setup = const PlatformSetup();
  ConfigOptions _options = const ConfigOptions();
  CoreEngine _engine = CoreEngine.xray;
  VpnMode _mode = VpnMode.vpn;
  String _dataDirectory = '';

  /// The running connection, or the last one. [restart] needs it after the
  /// connection ended.
  ConnectionSpec? _connection;

  // ---------------------------------------------------------------- lifecycle

  /// Prepares the plugin: applies the options, loads the saved settings, and
  /// picks up a connection that is still running from an earlier app start.
  ///
  /// [notification] and [options] replace the saved values; leave them out to
  /// keep those. Safe to call again.
  Future<void> initialize({
    NotificationOptions? notification,
    AndroidOptions android = const AndroidOptions(),
    IosOptions ios = const IosOptions(),
    DesktopOptions desktop = const DesktopOptions(),
    ConfigOptions? options,
  }) async {
    // The desktop platform learns from this where its settings are.
    _setup = PlatformSetup(
      notification: notification ?? _setup.notification,
      android: android,
      ios: ios,
      desktop: desktop,
    );
    await _platform.setup(_setup);

    if (notification != null) {
      await _saveNotification(notification);
    } else if (await _readJson('notification') case final saved?) {
      await _applyNotification(
        NotificationOptions(
          title: saved['title'] as String?,
          stopButtonText: saved['stopButtonText'] as String?,
          iconName: saved['iconName'] as String?,
          showSpeed: saved['showSpeed'] as bool? ?? true,
        ),
      );
    }
    if (options != null) {
      await setConfigOptions(options);
    } else if (await _readJson('config_options') case final saved?) {
      _options = ConfigOptions.fromJson(saved);
    }
    _engine = CoreEngine.fromString(await _platform.readSetting('core_engine'));
    _mode = await getServiceMode();
    _dataDirectory = await _platform.getDataDirectory();

    final session = _decodeObject(await _platform.getSession());
    if (session != null) _connection = ConnectionSpec.fromJson(session);
  }

  // ----------------------------------------------------------------- settings

  /// Options for generated configurations. They apply from the next
  /// connection; call [restart] to apply them to the running one.
  ConfigOptions get configOptions => _options;

  /// Saves [options].
  Future<void> setConfigOptions(ConfigOptions options) async {
    await _platform.writeSetting('config_options', jsonEncode(options));
    _options = options;
  }

  /// The core used when a call does not name one.
  Future<CoreEngine> getCoreEngine() async =>
      CoreEngine.fromString(await _platform.readSetting('core_engine'));

  /// Saves the core to use from the next connection on.
  Future<void> setCoreEngine(CoreEngine engine) async {
    await _platform.writeSetting('core_engine', engine.value);
    _engine = engine;
  }

  /// Whether connections use a device-wide tunnel or only local ports.
  ///
  /// Until [setServiceMode] is called, this is [VpnMode.vpn] on Android and
  /// iOS and [VpnMode.proxy] on macOS, Windows and Linux, where VPN mode asks
  /// for an administrator's password on every connect.
  Future<VpnMode> getServiceMode() async {
    final saved = await _platform.readSetting('service_mode');
    if (saved != null) return VpnMode.fromString(saved);
    return const {
          TargetPlatform.android,
          TargetPlatform.iOS,
        }.contains(defaultTargetPlatform)
        ? VpnMode.vpn
        : VpnMode.proxy;
  }

  /// Saves the mode to use from the next connection on.
  Future<void> setServiceMode(VpnMode mode) async {
    await _platform.writeSetting('service_mode', mode.value);
    _mode = mode;
  }

  /// Android: which apps use the tunnel.
  Future<PerAppProxyMode> getPerAppProxyMode() async =>
      PerAppProxyMode.fromString(await _platform.readSetting('per_app_mode'));

  /// Saves [mode]; it applies from the next connection on.
  Future<void> setPerAppProxyMode(PerAppProxyMode mode) =>
      _platform.writeSetting('per_app_mode', mode.value);

  /// Android: package names saved for [mode]. Include and exclude have a list
  /// each.
  Future<List<String>> getPerAppProxyList(PerAppProxyMode mode) async {
    final saved = await _platform.readSetting('per_app_${mode.value}_list');
    return saved == null ? [] : (jsonDecode(saved) as List).cast<String>();
  }

  /// Saves the package names for [mode].
  Future<void> setPerAppProxyList(
    List<String> packages,
    PerAppProxyMode mode,
  ) => _platform.writeSetting(
    'per_app_${mode.value}_list',
    jsonEncode(packages),
  );

  /// Changes and saves the notification shown while connected (Android).
  Future<void> setNotificationOptions(NotificationOptions options) async {
    await _saveNotification(options);
    await _applyNotification(options);
  }

  Future<void> _saveNotification(NotificationOptions options) =>
      _platform.writeSetting('notification', jsonEncode(options.toMap()));

  Future<void> _applyNotification(NotificationOptions options) {
    _setup = PlatformSetup(
      notification: options,
      android: _setup.android,
      ios: _setup.ios,
      desktop: _setup.desktop,
    );
    return _platform.setup(_setup);
  }

  Future<Map<String, dynamic>?> _readJson(String key) async =>
      _decodeObject(await _platform.readSetting(key));

  /// Null for missing or damaged text: a broken setting must not keep the app
  /// from starting.
  static Map<String, dynamic>? _decodeObject(String? text) {
    if (text == null || text.isEmpty) return null;
    try {
      final json = jsonDecode(text);
      return json is Map<String, dynamic> ? json : null;
    } on FormatException {
      return null;
    }
  }

  // ----------------------------------------------------------------- profiles

  /// The configuration that connecting to [profiles] would run, for display
  /// or export. Local ports set to 0 appear with their default numbers.
  String buildConfig(
    List<ProxyProfile> profiles, {
    CoreEngine? engine,
    ConfigOptions? options,
    VpnMode? mode,
    OutboundGroupType group = OutboundGroupType.urlTest,
  }) {
    final o = options ?? _options;
    const defaults = ConfigOptions();
    final spec = ConnectionSpec(
      engine: engine ?? _engine,
      mode: mode ?? _mode,
      platform: defaultTargetPlatform,
      profiles: profiles,
      group: group,
      options: o,
      socksPort: o.socksPort == 0 ? defaults.socksPort : o.socksPort,
      httpPort: o.httpPort == 0 ? defaults.httpPort : o.httpPort,
      dataDirectory: _dataDirectory,
    );
    _check(spec);
    return buildStartRequest(spec).config;
  }

  /// Downloads the subscription at [url] and reads its servers.
  ///
  /// Goes through the running connection when [throughProxy] is true and
  /// there is one.
  Future<Subscription> fetchSubscription(
    String url, {
    String? userAgent,
    Duration timeout = const Duration(seconds: 20),
    bool throughProxy = false,
  }) async => downloadSubscription(
    url,
    userAgent: userAgent ?? 'v2ray_box/2.0',
    timeout: timeout,
    proxy: throughProxy ? await _runningProxy() : null,
  );

  // --------------------------------------------------------------- connection

  /// Connects to the server in a share [link].
  Future<void> connect(
    String link, {
    String name = '',
    CoreEngine? engine,
  }) async => _connect([_parse(link)], name: name, engine: engine);

  /// Connects to [profile], through [detour] when given.
  Future<void> connectProfile(
    ProxyProfile profile, {
    ProxyProfile? detour,
    CoreEngine? engine,
  }) => _connect([profile.copyWith(detour: detour)], engine: engine);

  /// Connects to several servers at once; [group] says how one is picked.
  Future<void> connectProfiles(
    List<ProxyProfile> profiles, {
    OutboundGroupType group = OutboundGroupType.urlTest,
    String name = '',
    CoreEngine? engine,
  }) => _connect(profiles, group: group, name: name, engine: engine);

  /// Connects with a complete core configuration.
  ///
  /// The plugin only adds what is missing: a tunnel inbound in VPN mode, local
  /// ports when there are none, and the traffic counters. [engine] is detected
  /// from the configuration when it is not given.
  Future<void> connectWithJson(
    String configJson, {
    String name = '',
    CoreEngine? engine,
  }) async => _start(
    await _spec(
      engine:
          engine ??
          CoreEngine.ofConfig(decodeConfig(configJson)) ??
          await getCoreEngine(),
      name: name,
      rawConfig: configJson,
    ),
  );

  Future<void> _connect(
    List<ProxyProfile> profiles, {
    OutboundGroupType group = OutboundGroupType.urlTest,
    String name = '',
    CoreEngine? engine,
  }) async => _start(
    await _spec(
      engine: engine ?? await getCoreEngine(),
      profiles: profiles,
      group: group,
      name: name.isEmpty && profiles.length == 1 ? profiles.single.name : name,
    ),
  );

  static ProxyProfile _parse(String link) {
    try {
      return ProxyProfile.parse(link);
    } on FormatException catch (e) {
      throw V2rayBoxException(V2rayBoxErrorCode.invalidConfig, e.message);
    }
  }

  /// Settles everything that is decided per connection: mode, free ports and
  /// the Clash API secret.
  Future<ConnectionSpec> _spec({
    required CoreEngine engine,
    required String name,
    List<ProxyProfile> profiles = const [],
    OutboundGroupType group = OutboundGroupType.urlTest,
    String? rawConfig,
  }) async {
    final ports = await freePorts(3);
    final random = Random.secure();
    return ConnectionSpec(
      engine: engine,
      mode: await getServiceMode(),
      platform: defaultTargetPlatform,
      name: name,
      profiles: profiles,
      rawConfig: rawConfig,
      group: group,
      options: _options,
      socksPort: _options.socksPort == 0 ? ports[0] : _options.socksPort,
      httpPort: _options.httpPort == 0 ? ports[1] : _options.httpPort,
      statsPort: ports[2],
      secret: [
        for (var i = 0; i < 16; i++)
          random.nextInt(256).toRadixString(16).padLeft(2, '0'),
      ].join(),
      dataDirectory: await _platform.getDataDirectory(),
      startedAt: DateTime.now(),
    );
  }

  Future<void> _start(ConnectionSpec spec) async {
    _check(spec);
    final needsGeo =
        spec.engine == CoreEngine.xray &&
        spec.rawConfig == null &&
        spec.options.routing.needsGeoData;
    if (needsGeo && !await geoAssets.isInstalled()) {
      throw const V2rayBoxException(
        V2rayBoxErrorCode.invalidConfig,
        'The routing options need geo data; call geoAssets.update() first',
      );
    }
    final mode = await getPerAppProxyMode();
    final request = buildStartRequest(
      spec,
      perApp: PerAppSpec(
        mode: mode,
        packages: mode == PerAppProxyMode.off
            ? const []
            : await getPerAppProxyList(mode),
      ),
    );
    // Set first: the status can change before the platform call returns, and
    // whoever hears of it must find this connection, not the one before.
    final previous = _connection;
    _connection = spec;
    try {
      await _platform.start(request);
    } on Object {
      _connection = previous;
      rethrow;
    }
  }

  /// Refuses what the selected core cannot run, naming what can.
  static void _check(ConnectionSpec spec) {
    if (spec.rawConfig != null) return;
    if (spec.profiles.isEmpty) {
      throw const V2rayBoxException(
        V2rayBoxErrorCode.invalidConfig,
        'No profile to connect to',
      );
    }
    for (final profile in spec.profiles) {
      final reason = profile.unsupportedReason(spec.engine);
      if (reason == null) continue;
      throw V2rayBoxException(
        V2rayBoxErrorCode.unsupported,
        spec.isGroup ? '"${profile.name}": $reason' : reason,
      );
    }
    if (!spec.isGroup) return;
    final wanted = switch (spec.group) {
      OutboundGroupType.selector => CoreEngine.singbox,
      OutboundGroupType.loadBalance => CoreEngine.xray,
      OutboundGroupType.urlTest => spec.engine,
    };
    if (wanted != spec.engine) {
      throw V2rayBoxException(
        V2rayBoxErrorCode.unsupported,
        'A ${spec.group.name} group needs ${wanted.value}',
      );
    }
  }

  /// Ends the connection.
  Future<void> disconnect() => _platform.stop();

  /// The running connection: its core, mode, servers and local ports, with the
  /// number that was chosen for a port set to 0. Null when nothing is
  /// connected. After an app start it describes the connection that
  /// [initialize] picked up, so an app need not remember it.
  Future<ActiveConnection?> getActiveConnection() async {
    final connection = _connection;
    if (connection == null ||
        await _platform.getStatus() == VpnStatus.stopped) {
      return null;
    }
    return ActiveConnection(
      engine: connection.engine,
      mode: connection.mode,
      name: connection.name,
      profiles: connection.profiles,
      group: connection.group,
      localProxy: buildStartRequest(connection).localProxy,
      startedAt: connection.startedAt,
    );
  }

  /// Connects again to the same servers with the current options.
  Future<void> restart() async {
    final last = _connection;
    if (last == null) {
      throw const V2rayBoxException(
        V2rayBoxErrorCode.startFailed,
        'There is no connection to restart',
      );
    }
    await _start(
      await _spec(
        engine: last.engine,
        name: last.name,
        profiles: last.profiles,
        group: last.group,
        rawConfig: last.rawConfig,
      ),
    );
  }

  /// Whether the user has allowed this app to create a VPN.
  Future<bool> checkVpnPermission() => _platform.checkVpnPermission();

  /// Asks the user for the VPN permission; true when granted.
  Future<bool> requestVpnPermission() => _platform.requestVpnPermission();

  /// The current status.
  Future<VpnStatus> getStatus() => _platform.getStatus();

  // -------------------------------------------------------------- observation

  /// The status now and after every change.
  Stream<VpnStatus> watchStatus() => _platform.watchStatus();

  /// Speed and traffic, about once a second while connected.
  Stream<VpnStats> watchStats() => _platform.watchStats();

  /// Problems, such as a core that failed to start.
  Stream<VpnAlert> watchAlerts() => _platform.watchAlerts();

  /// Log lines as they are written.
  Stream<LogEntry> watchLogs() => _platform.watchLogs();

  /// The latest log lines, oldest first.
  Future<List<String>> getLogs() => _platform.getLogs();

  /// Empties the log.
  Future<void> clearLogs() => _platform.clearLogs();

  /// Traffic of all connections since the last [resetTotalTraffic].
  Future<TotalTraffic> getTotalTraffic() => _platform.getTotalTraffic();

  /// Sets the total traffic back to zero.
  Future<void> resetTotalTraffic() => _platform.resetTotalTraffic();

  // --------------------------------------------------------------------- ping

  /// Delay of the server in [link] in milliseconds, or -1. [timeout] is in
  /// milliseconds.
  Future<int> ping(
    String link, {
    int timeout = 7000,
    PingMode mode = PingMode.real,
  }) async => (await pingAll([link], timeout: timeout, mode: mode))[link]!;

  /// Delays of several servers by link; -1 for failures and for links that
  /// cannot be parsed. [watchPingResults] reports each one as it arrives.
  Future<Map<String, int>> pingAll(
    List<String> links, {
    int timeout = 7000,
    PingMode mode = PingMode.real,
    int concurrency = 10,
  }) async {
    final delays = {for (final link in links) link: -1};
    final parsed = {
      for (final link in delays.keys) link: ?ProxyProfile.tryParse(link),
    };
    final tested = parsed.keys.toList();
    await _ping(
      parsed.values.toList(),
      (i, delay) => delays[tested[i]] = delay,
      linkOf: (i) => tested[i],
      timeout: timeout,
      mode: mode,
      concurrency: concurrency,
    );
    return delays;
  }

  /// Like [pingAll] for profiles; the result has the order of [profiles].
  Future<List<int>> pingProfiles(
    List<ProxyProfile> profiles, {
    int timeout = 7000,
    PingMode mode = PingMode.real,
    int concurrency = 10,
  }) async {
    final delays = List.filled(profiles.length, -1);
    await _ping(
      profiles,
      (i, delay) => delays[i] = delay,
      linkOf: (_) => '',
      timeout: timeout,
      mode: mode,
      concurrency: concurrency,
    );
    return delays;
  }

  Future<void> _ping(
    List<ProxyProfile> profiles,
    void Function(int index, int delay) onResult, {
    required String Function(int index) linkOf,
    required int timeout,
    required PingMode mode,
    required int concurrency,
  }) async {
    if (profiles.isEmpty) return;
    await _pingEngine.run(
      profiles,
      mode: mode,
      preferred: await getCoreEngine(),
      options: _options,
      timeout: Duration(milliseconds: timeout),
      concurrency: max(1, concurrency),
      onResult: (i, delay) {
        onResult(i, delay);
        _pingResults.add(
          PingResult(profile: profiles[i], link: linkOf(i), delay: delay),
        );
      },
    );
  }

  /// Every result of [ping], [pingAll] and [pingProfiles] as it arrives.
  Stream<PingResult> watchPingResults() => _pingResults.stream;

  /// Delay of a request through the running connection in milliseconds, or -1.
  /// [timeout] is in milliseconds.
  Future<int> pingConnected({int timeout = 7000}) async {
    final proxy = await _runningProxy();
    return proxy == null
        ? -1
        : httpDelay(
            _options.connectionTestUrl,
            proxy,
            Duration(milliseconds: timeout),
          );
  }

  /// `findProxy` value of the running connection's local port; null when there
  /// is none, so that downloads then go directly.
  Future<String?> _runningProxy() async {
    final connection = _connection;
    if (connection == null ||
        await _platform.getStatus() != VpnStatus.started) {
      return null;
    }
    final local = buildStartRequest(connection).localProxy;
    final port = local.anyHttpPort;
    if (port == 0) return null;
    return localProxy(port, username: local.username, password: local.password);
  }

  // ---------------------------------------------------------- outbound groups

  /// The server groups of the running connection with the member in use and
  /// the last delays. sing-box only; empty with Xray.
  Future<List<OutboundGroup>> getOutboundGroups() async {
    final connection = _connection;
    if (connection == null || connection.engine != CoreEngine.singbox) {
      return const [];
    }
    final names = {
      for (final (i, p) in connection.profiles.indexed)
        if (p.name.isNotEmpty) connection.memberTags[i]: p.name,
    };
    return _clashApi().groups((tag) => names[tag] ?? tag);
  }

  /// Makes a selector group use the member [tag]. sing-box only.
  Future<void> selectOutbound(String group, String tag) async =>
      _clashApi().select(group, tag);

  /// Tests every member of [group] now; read the delays with
  /// [getOutboundGroups]. sing-box only.
  Future<void> urlTestGroup(String group) async =>
      _clashApi().test(group, _options.connectionTestUrl);

  ClashApi _clashApi() {
    final connection = _connection;
    if (connection == null) {
      throw const V2rayBoxException(
        V2rayBoxErrorCode.startFailed,
        'Not connected',
      );
    }
    if (connection.engine != CoreEngine.singbox) {
      throw const V2rayBoxException(
        V2rayBoxErrorCode.unsupported,
        'Outbound groups can only be controlled with singbox',
      );
    }
    return ClashApi(buildStartRequest(connection).stats!);
  }

  // ----------------------------------------------------------- info and tools

  /// Which cores are available, their versions, and what the platform can do.
  Future<CoreInfo> getCoreInfo() => _platform.getCoreInfo();

  /// Asks the core to check a configuration; an empty string means valid.
  /// [engine] is detected from the configuration when it is not given.
  Future<String> checkConfigJson(
    String configJson, {
    CoreEngine? engine,
  }) async {
    final Map<String, dynamic> json;
    try {
      json = decodeConfig(configJson);
    } on V2rayBoxException catch (e) {
      return e.message!;
    }
    return _platform.validateConfig(
      engine ?? CoreEngine.ofConfig(json) ?? await getCoreEngine(),
      configJson,
    );
  }

  /// The configuration of the running connection, or an empty string.
  Future<String> getActiveConfig() async {
    final connection = _connection;
    final stopped = await _platform.getStatus() == VpnStatus.stopped;
    return connection == null || stopped
        ? ''
        : buildStartRequest(connection).config;
  }

  /// Installed apps for the per-app proxy lists (Android; empty elsewhere).
  Future<List<AppInfo>> getInstalledApps() => _platform.getInstalledApps();

  /// The icon of an app as base64-encoded PNG (Android).
  Future<String?> getAppIcon(String packageName) =>
      _platform.getAppIcon(packageName);

  /// Geo data files used by Xray routing rules.
  late final GeoAssets geoAssets = GeoAssets(_platform, proxy: _runningProxy);

  // --------------------------------------------------------------- 1.x names

  /// Use [buildConfig].
  @Deprecated('Use buildConfig([ProxyProfile.parse(link)])')
  Future<String> generateConfig(String configLink) async =>
      buildConfig([_parse(configLink)]);

  /// Use [ProxyProfile.parse].
  @Deprecated('Use ProxyProfile.parse(link)')
  ProxyProfile parseConfigLink(String link) => ProxyProfile.parse(link);

  /// Use [ProxyProfile.tryParse].
  @Deprecated('Use ProxyProfile.tryParse(link) != null')
  bool isValidConfigLink(String link) => ProxyProfile.tryParse(link) != null;

  /// Use [VpnStats.formatBytes].
  @Deprecated('Use VpnStats.formatBytes(bytes)')
  Future<String> formatBytes(int bytes) async => VpnStats.formatBytes(bytes);

  /// Use [ConfigOptions.connectionTestUrl].
  @Deprecated('Use setConfigOptions with connectionTestUrl')
  Future<void> setPingTestUrl(String url) =>
      setConfigOptions(_options.copyWith(connectionTestUrl: url));

  /// Use [ConfigOptions.connectionTestUrl].
  @Deprecated('Use configOptions.connectionTestUrl')
  Future<String> getPingTestUrl() async => _options.connectionTestUrl;

  /// Use [ConfigOptions.logLevel].
  @Deprecated('Use setConfigOptions with logLevel')
  Future<void> setDebugMode(bool enabled) => setConfigOptions(
    _options.copyWith(logLevel: enabled ? LogLevel.debug : LogLevel.warning),
  );

  /// Use [ConfigOptions.logLevel].
  @Deprecated('Use configOptions.logLevel')
  Future<bool> getDebugMode() async => _options.logLevel == LogLevel.debug;

  /// Use [setNotificationOptions].
  @Deprecated('Use setNotificationOptions')
  Future<void> setNotificationTitle(String title) =>
      setNotificationOptions(_setup.notification.copyWith(title: title));

  /// Use [setNotificationOptions].
  @Deprecated('Use setNotificationOptions')
  Future<void> setNotificationStopButtonText(String text) =>
      setNotificationOptions(
        _setup.notification.copyWith(stopButtonText: text),
      );

  /// Use [setNotificationOptions].
  @Deprecated('Use setNotificationOptions')
  Future<void> setNotificationIcon(String iconName) =>
      setNotificationOptions(_setup.notification.copyWith(iconName: iconName));
}
