import '../../../core/v2ray_box_types.dart';
import 'app_settings.dart';

/// Settings, and what the device can do.
abstract interface class SettingsRepository {
  /// Prepares the plugin. Has to finish before anything else is asked of it.
  Future<void> initialize();

  /// Available cores and platform features.
  Future<CoreInfo> coreInfo();

  Future<AppSettings> load();

  /// Stores what differs between [before] and [after].
  Future<void> save(AppSettings before, AppSettings after);

  Future<PerAppSettings> loadPerApp();

  Future<void> savePerApp(PerAppSettings settings);

  Future<List<AppInfo>> installedApps();

  /// PNG of an app icon as base64; null when there is none.
  Future<String?> appIcon(String package);

  /// The geo data files that Xray's region and ad rules read.
  Future<List<GeoAssetStatus>> geoData();

  /// Downloads the geo data files.
  Future<void> updateGeoData();
}
