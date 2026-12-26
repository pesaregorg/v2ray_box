import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:v2ray_box/v2ray_box.dart';

import '../domain/app_settings.dart';
import '../domain/settings_repository.dart';

/// [SettingsRepository] over the plugin, which stores most settings itself,
/// and the app's preferences for the rest.
class BoxSettingsRepository implements SettingsRepository {
  BoxSettingsRepository(this._box, this._preferences);

  static const _key = 'app';

  final V2rayBox _box;
  final SharedPreferencesAsync _preferences;

  @override
  Future<void> initialize() async => _apply(await _loadPreferences());

  /// The options that `initialize` takes are not stored by the plugin, so they
  /// are passed on every start and again after a change.
  Future<void> _apply(AppPreferences app) => _box.initialize(
    notification: NotificationOptions(showSpeed: app.speedInNotification),
    android: AndroidOptions(
      startOnBoot: app.startOnBoot,
      quickSettingsTile: app.quickSettingsTile,
    ),
    ios: IosOptions(killSwitch: app.killSwitch, onDemand: app.onDemand),
  );

  Future<AppPreferences> _loadPreferences() async {
    final saved = await _preferences.getString(_key);
    return saved == null
        ? const AppPreferences()
        : AppPreferences.fromJson(jsonDecode(saved) as Map<String, dynamic>);
  }

  @override
  Future<CoreInfo> coreInfo() => _box.getCoreInfo();

  @override
  Future<AppSettings> load() async => AppSettings(
    engine: await _box.getCoreEngine(),
    mode: await _box.getServiceMode(),
    options: _box.configOptions,
    app: await _loadPreferences(),
  );

  @override
  Future<void> save(AppSettings before, AppSettings after) async {
    if (after.engine != before.engine) await _box.setCoreEngine(after.engine);
    if (after.mode != before.mode) await _box.setServiceMode(after.mode);
    if (!identical(after.options, before.options)) {
      await _box.setConfigOptions(after.options);
    }
    if (!identical(after.app, before.app)) {
      await _preferences.setString(_key, jsonEncode(after.app.toJson()));
      if (after.app.appearance == before.app.appearance) {
        await _apply(after.app);
      }
    }
  }

  @override
  Future<PerAppSettings> loadPerApp() async => PerAppSettings(
    mode: await _box.getPerAppProxyMode(),
    included: {...await _box.getPerAppProxyList(PerAppProxyMode.include)},
    excluded: {...await _box.getPerAppProxyList(PerAppProxyMode.exclude)},
  );

  @override
  Future<void> savePerApp(PerAppSettings settings) async {
    await _box.setPerAppProxyMode(settings.mode);
    if (settings.mode != PerAppProxyMode.off) {
      await _box.setPerAppProxyList(settings.packages.toList(), settings.mode);
    }
  }

  @override
  Future<List<AppInfo>> installedApps() => _box.getInstalledApps();

  @override
  Future<String?> appIcon(String package) => _box.getAppIcon(package);

  @override
  Future<List<GeoAssetStatus>> geoData() => _box.geoAssets.status();

  @override
  Future<void> updateGeoData() => _box.geoAssets.update();
}
