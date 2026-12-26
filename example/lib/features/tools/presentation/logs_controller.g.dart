// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'logs_controller.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The log while its page is open: the latest lines, then live.

@ProviderFor(LogsController)
final logsControllerProvider = LogsControllerProvider._();

/// The log while its page is open: the latest lines, then live.
final class LogsControllerProvider
    extends $AsyncNotifierProvider<LogsController, List<LogLine>> {
  /// The log while its page is open: the latest lines, then live.
  LogsControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'logsControllerProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$logsControllerHash();

  @$internal
  @override
  LogsController create() => LogsController();
}

String _$logsControllerHash() => r'3aba3ebca98796aa01baeb198d0fe284bafd94e4';

/// The log while its page is open: the latest lines, then live.

abstract class _$LogsController extends $AsyncNotifier<List<LogLine>> {
  FutureOr<List<LogLine>> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<AsyncValue<List<LogLine>>, List<LogLine>>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AsyncValue<List<LogLine>>, List<LogLine>>,
              AsyncValue<List<LogLine>>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
