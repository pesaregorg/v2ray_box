// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'profiles_controller.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The profile list. The rules are in [ProfileLibrary]; this class adds what
/// needs the outside: storage, downloads, new ids.

@ProviderFor(ProfilesController)
final profilesControllerProvider = ProfilesControllerProvider._();

/// The profile list. The rules are in [ProfileLibrary]; this class adds what
/// needs the outside: storage, downloads, new ids.
final class ProfilesControllerProvider
    extends $AsyncNotifierProvider<ProfilesController, ProfileLibrary> {
  /// The profile list. The rules are in [ProfileLibrary]; this class adds what
  /// needs the outside: storage, downloads, new ids.
  ProfilesControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'profilesControllerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$profilesControllerHash();

  @$internal
  @override
  ProfilesController create() => ProfilesController();
}

String _$profilesControllerHash() =>
    r'37a71f1b6f9f2fd86b476e2233811e6a952f0063';

/// The profile list. The rules are in [ProfileLibrary]; this class adds what
/// needs the outside: storage, downloads, new ids.

abstract class _$ProfilesController extends $AsyncNotifier<ProfileLibrary> {
  FutureOr<ProfileLibrary> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<AsyncValue<ProfileLibrary>, ProfileLibrary>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AsyncValue<ProfileLibrary>, ProfileLibrary>,
              AsyncValue<ProfileLibrary>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// Runs delay tests, one at a time: the plugin has a single slot for them.

@ProviderFor(DelayTestController)
final delayTestControllerProvider = DelayTestControllerProvider._();

/// Runs delay tests, one at a time: the plugin has a single slot for them.
final class DelayTestControllerProvider
    extends $NotifierProvider<DelayTestController, DelayTest> {
  /// Runs delay tests, one at a time: the plugin has a single slot for them.
  DelayTestControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'delayTestControllerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$delayTestControllerHash();

  @$internal
  @override
  DelayTestController create() => DelayTestController();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(DelayTest value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<DelayTest>(value),
    );
  }
}

String _$delayTestControllerHash() =>
    r'98d0495f0361b9a064115f46795a071703ea595b';

/// Runs delay tests, one at a time: the plugin has a single slot for them.

abstract class _$DelayTestController extends $Notifier<DelayTest> {
  DelayTest build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<DelayTest, DelayTest>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<DelayTest, DelayTest>,
              DelayTest,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
