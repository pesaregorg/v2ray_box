import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../domain/log_line.dart';
import '../tools_providers.dart';

part 'logs_controller.g.dart';

/// The log while its page is open: the latest lines, then live.
@riverpod
class LogsController extends _$LogsController {
  static const _limit = 1000;

  @override
  Future<List<LogLine>> build() async {
    final repository = ref.watch(logsRepositoryProvider);
    // Lines that arrive while the older ones are read wait here.
    final arrived = <LogLine>[];
    Timer? flush;
    void publish() {
      flush = null;
      if (state.value case final lines?) {
        final all = [...lines, ...arrived];
        arrived.clear();
        state = AsyncData(
          all.length > _limit ? all.sublist(all.length - _limit) : all,
        );
      }
    }

    final subscription = repository.watch().listen((text) {
      if (text == null) {
        arrived.clear();
        state = const AsyncData([]);
        return;
      }
      arrived.add(LogLine.parse(text));
      // A busy core writes many lines a second; a few updates are enough.
      flush ??= Timer(const Duration(milliseconds: 250), publish);
    });
    ref.onDispose(() {
      flush?.cancel();
      subscription.cancel();
    });
    return [for (final text in await repository.latest()) LogLine.parse(text)];
  }

  Future<void> clear() => ref.read(logsRepositoryProvider).clear();
}
