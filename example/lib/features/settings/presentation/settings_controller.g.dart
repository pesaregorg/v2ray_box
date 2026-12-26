// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'settings_controller.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Prepares the plugin. Everything that uses it waits for this.
///
/// The value is null when all went well. A platform without support reports
/// that here once; the app stays usable, only connecting fails.

@ProviderFor(startup)
final startupProvider = StartupProvider._();

/// Prepares the plugin. Everything that uses it waits for this.
///
/// The value is null when all went well. A platform without support reports
/// that here once; the app stays usable, only connecting fails.

final class StartupProvider
    extends
        $FunctionalProvider<
          AsyncValue<V2rayBoxException?>,
          V2rayBoxException?,
          FutureOr<V2rayBoxException?>
        >
    with
        $FutureModifier<V2rayBoxException?>,
        $FutureProvider<V2rayBoxException?> {
  /// Prepares the plugin. Everything that uses it waits for this.
  ///
  /// The value is null when all went well. A platform without support reports
  /// that here once; the app stays usable, only connecting fails.
  StartupProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'startupProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$startupHash();

  @$internal
  @override
  $FutureProviderElement<V2rayBoxException?> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<V2rayBoxException?> create(Ref ref) {
    return startup(ref);
  }
}

String _$startupHash() => r'75cd7fd272c12cc4b55a1e13eb220620ab17f3f3';

/// Cores and features of this device; empty when the platform has none.

@ProviderFor(coreInfo)
final coreInfoProvider = CoreInfoProvider._();

/// Cores and features of this device; empty when the platform has none.

final class CoreInfoProvider
    extends
        $FunctionalProvider<AsyncValue<CoreInfo>, CoreInfo, FutureOr<CoreInfo>>
    with $FutureModifier<CoreInfo>, $FutureProvider<CoreInfo> {
  /// Cores and features of this device; empty when the platform has none.
  CoreInfoProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'coreInfoProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$coreInfoHash();

  @$internal
  @override
  $FutureProviderElement<CoreInfo> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<CoreInfo> create(Ref ref) {
    return coreInfo(ref);
  }
}

String _$coreInfoHash() => r'ea8e406054584d0d1de9be0768de7ef91d1c7ec9';

@ProviderFor(SettingsController)
final settingsControllerProvider = SettingsControllerProvider._();

final class SettingsControllerProvider
    extends $AsyncNotifierProvider<SettingsController, AppSettings> {
  SettingsControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'settingsControllerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$settingsControllerHash();

  @$internal
  @override
  SettingsController create() => SettingsController();
}

String _$settingsControllerHash() =>
    r'd3d38994ab1b04abed0d9bfe89f491a4e26dda5b';

abstract class _$SettingsController extends $AsyncNotifier<AppSettings> {
  FutureOr<AppSettings> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<AsyncValue<AppSettings>, AppSettings>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AsyncValue<AppSettings>, AppSettings>,
              AsyncValue<AppSettings>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

@ProviderFor(PerAppController)
final perAppControllerProvider = PerAppControllerProvider._();

final class PerAppControllerProvider
    extends $AsyncNotifierProvider<PerAppController, PerAppSettings> {
  PerAppControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'perAppControllerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$perAppControllerHash();

  @$internal
  @override
  PerAppController create() => PerAppController();
}

String _$perAppControllerHash() => r'ff9afea19660afb54f86bd0c22a0fb10cff386e4';

abstract class _$PerAppController extends $AsyncNotifier<PerAppSettings> {
  FutureOr<PerAppSettings> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<AsyncValue<PerAppSettings>, PerAppSettings>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AsyncValue<PerAppSettings>, PerAppSettings>,
              AsyncValue<PerAppSettings>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// Installed apps by name.

@ProviderFor(installedApps)
final installedAppsProvider = InstalledAppsProvider._();

/// Installed apps by name.

final class InstalledAppsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<AppInfo>>,
          List<AppInfo>,
          FutureOr<List<AppInfo>>
        >
    with $FutureModifier<List<AppInfo>>, $FutureProvider<List<AppInfo>> {
  /// Installed apps by name.
  InstalledAppsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'installedAppsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$installedAppsHash();

  @$internal
  @override
  $FutureProviderElement<List<AppInfo>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<AppInfo>> create(Ref ref) {
    return installedApps(ref);
  }
}

String _$installedAppsHash() => r'70e5d36c32fa593d0c507f0988a9ba8533e71eff';

@ProviderFor(appIcon)
final appIconProvider = AppIconFamily._();

final class AppIconProvider
    extends $FunctionalProvider<AsyncValue<String?>, String?, FutureOr<String?>>
    with $FutureModifier<String?>, $FutureProvider<String?> {
  AppIconProvider._({
    required AppIconFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'appIconProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$appIconHash();

  @override
  String toString() {
    return r'appIconProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<String?> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<String?> create(Ref ref) {
    final argument = this.argument as String;
    return appIcon(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is AppIconProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$appIconHash() => r'1801881fd3cc01d472ba3f7986f25bb84a825073';

final class AppIconFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<String?>, String> {
  AppIconFamily._()
    : super(
        retry: null,
        name: r'appIconProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  AppIconProvider call(String package) =>
      AppIconProvider._(argument: package, from: this);

  @override
  String toString() => r'appIconProvider';
}

/// The geo data files, and their download.

@ProviderFor(GeoDataController)
final geoDataControllerProvider = GeoDataControllerProvider._();

/// The geo data files, and their download.
final class GeoDataControllerProvider
    extends $AsyncNotifierProvider<GeoDataController, List<GeoAssetStatus>> {
  /// The geo data files, and their download.
  GeoDataControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'geoDataControllerProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$geoDataControllerHash();

  @$internal
  @override
  GeoDataController create() => GeoDataController();
}

String _$geoDataControllerHash() => r'94e177f6fa2449bc73427391b573a2b7a9c47a42';

/// The geo data files, and their download.

abstract class _$GeoDataController
    extends $AsyncNotifier<List<GeoAssetStatus>> {
  FutureOr<List<GeoAssetStatus>> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref
            as $Ref<AsyncValue<List<GeoAssetStatus>>, List<GeoAssetStatus>>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<
                AsyncValue<List<GeoAssetStatus>>,
                List<GeoAssetStatus>
              >,
              AsyncValue<List<GeoAssetStatus>>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
