// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'tools_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(logsRepository)
final logsRepositoryProvider = LogsRepositoryProvider._();

final class LogsRepositoryProvider
    extends $FunctionalProvider<LogsRepository, LogsRepository, LogsRepository>
    with $Provider<LogsRepository> {
  LogsRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'logsRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$logsRepositoryHash();

  @$internal
  @override
  $ProviderElement<LogsRepository> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  LogsRepository create(Ref ref) {
    return logsRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(LogsRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<LogsRepository>(value),
    );
  }
}

String _$logsRepositoryHash() => r'e98f4d309f91885031274b7621009eac57b985ce';
