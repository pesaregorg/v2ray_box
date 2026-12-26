// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'v2ray_box_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The plugin. Tests override this with `V2rayBox.forPlatform(fake)`.

@ProviderFor(v2rayBox)
final v2rayBoxProvider = V2rayBoxProvider._();

/// The plugin. Tests override this with `V2rayBox.forPlatform(fake)`.

final class V2rayBoxProvider
    extends $FunctionalProvider<V2rayBox, V2rayBox, V2rayBox>
    with $Provider<V2rayBox> {
  /// The plugin. Tests override this with `V2rayBox.forPlatform(fake)`.
  V2rayBoxProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'v2rayBoxProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$v2rayBoxHash();

  @$internal
  @override
  $ProviderElement<V2rayBox> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  V2rayBox create(Ref ref) {
    return v2rayBox(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(V2rayBox value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<V2rayBox>(value),
    );
  }
}

String _$v2rayBoxHash() => r'08d5bcfbf89e9180055ef847fb2c551114bd9ae4';

/// Storage for what belongs to the app: profiles, subscriptions, theme.

@ProviderFor(preferences)
final preferencesProvider = PreferencesProvider._();

/// Storage for what belongs to the app: profiles, subscriptions, theme.

final class PreferencesProvider
    extends
        $FunctionalProvider<
          SharedPreferencesAsync,
          SharedPreferencesAsync,
          SharedPreferencesAsync
        >
    with $Provider<SharedPreferencesAsync> {
  /// Storage for what belongs to the app: profiles, subscriptions, theme.
  PreferencesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'preferencesProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$preferencesHash();

  @$internal
  @override
  $ProviderElement<SharedPreferencesAsync> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  SharedPreferencesAsync create(Ref ref) {
    return preferences(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SharedPreferencesAsync value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SharedPreferencesAsync>(value),
    );
  }
}

String _$preferencesHash() => r'ce1b270fad38181583bfdeab2f508c8c25328b3f';
