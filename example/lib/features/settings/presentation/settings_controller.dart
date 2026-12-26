import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/v2ray_box_types.dart';
import '../domain/app_settings.dart';
import '../settings_providers.dart';

part 'settings_controller.g.dart';

/// Prepares the plugin. Everything that uses it waits for this.
///
/// The value is null when all went well. A platform without support reports
/// that here once; the app stays usable, only connecting fails.
@Riverpod(keepAlive: true)
Future<V2rayBoxException?> startup(Ref ref) async {
  try {
    await ref.watch(settingsRepositoryProvider).initialize();
    return null;
  } on V2rayBoxException catch (e) {
    return e;
  }
}

/// Cores and features of this device; empty when the platform has none.
@Riverpod(keepAlive: true)
Future<CoreInfo> coreInfo(Ref ref) async {
  await ref.watch(startupProvider.future);
  try {
    return await ref.watch(settingsRepositoryProvider).coreInfo();
  } on V2rayBoxException {
    return const CoreInfo();
  }
}

@Riverpod(keepAlive: true)
class SettingsController extends _$SettingsController {
  @override
  Future<AppSettings> build() async {
    await ref.watch(startupProvider.future);
    try {
      return await ref.watch(settingsRepositoryProvider).load();
    } on V2rayBoxException {
      return const AppSettings();
    }
  }

  /// Applies [change] at once and stores it. Goes back and throws when it
  /// cannot be stored.
  Future<void> change(AppSettings Function(AppSettings) change) async {
    final before = await future;
    final after = change(before);
    state = AsyncData(after);
    try {
      await ref.read(settingsRepositoryProvider).save(before, after);
    } catch (_) {
      state = AsyncData(before);
      rethrow;
    }
  }

  Future<void> changeOptions(ConfigOptions Function(ConfigOptions) change) =>
      this.change((s) => s.copyWith(options: change(s.options)));

  Future<void> changeApp(AppPreferences Function(AppPreferences) change) =>
      this.change((s) => s.copyWith(app: change(s.app)));
}

@Riverpod(keepAlive: true)
class PerAppController extends _$PerAppController {
  @override
  Future<PerAppSettings> build() async {
    await ref.watch(startupProvider.future);
    return ref.watch(settingsRepositoryProvider).loadPerApp();
  }

  Future<void> change(PerAppSettings Function(PerAppSettings) change) async {
    final before = await future;
    final after = change(before);
    state = AsyncData(after);
    try {
      await ref.read(settingsRepositoryProvider).savePerApp(after);
    } catch (_) {
      state = AsyncData(before);
      rethrow;
    }
  }
}

/// Installed apps by name.
@riverpod
Future<List<AppInfo>> installedApps(Ref ref) async {
  final apps = await ref.watch(settingsRepositoryProvider).installedApps();
  return apps
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
}

@riverpod
Future<String?> appIcon(Ref ref, String package) =>
    ref.watch(settingsRepositoryProvider).appIcon(package);

/// The geo data files, and their download.
@riverpod
class GeoDataController extends _$GeoDataController {
  @override
  Future<List<GeoAssetStatus>> build() async {
    await ref.watch(startupProvider.future);
    return ref.watch(settingsRepositoryProvider).geoData();
  }

  Future<void> download() async {
    final link = ref.keepAlive();
    final repository = ref.read(settingsRepositoryProvider);
    state = const AsyncLoading();
    try {
      await repository.updateGeoData();
    } finally {
      state = await AsyncValue.guard(repository.geoData);
      link.close();
    }
  }
}
