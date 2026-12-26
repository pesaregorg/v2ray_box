// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_shell.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Index of the main screen in front.

@ProviderFor(CurrentDestination)
final currentDestinationProvider = CurrentDestinationProvider._();

/// Index of the main screen in front.
final class CurrentDestinationProvider
    extends $NotifierProvider<CurrentDestination, int> {
  /// Index of the main screen in front.
  CurrentDestinationProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'currentDestinationProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$currentDestinationHash();

  @$internal
  @override
  CurrentDestination create() => CurrentDestination();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(int value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<int>(value),
    );
  }
}

String _$currentDestinationHash() =>
    r'42184663383be46f76fd29cd12e3116daed2aac8';

/// Index of the main screen in front.

abstract class _$CurrentDestination extends $Notifier<int> {
  int build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<int, int>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<int, int>,
              int,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
