import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/v2ray_box_types.dart';
import '../../profiles/presentation/profiles_controller.dart';
import '../../settings/presentation/settings_controller.dart';
import '../connection_providers.dart';
import '../domain/connection_info.dart';

part 'connection_controller.g.dart';

@Riverpod(keepAlive: true)
Stream<VpnStatus> vpnStatus(Ref ref) async* {
  await ref.watch(startupProvider.future);
  yield* ref.watch(connectionRepositoryProvider).watchStatus();
}

@Riverpod(keepAlive: true)
Stream<VpnAlert> vpnAlerts(Ref ref) async* {
  await ref.watch(startupProvider.future);
  yield* ref.watch(connectionRepositoryProvider).watchAlerts();
}

@Riverpod(keepAlive: true)
class ConnectionController extends _$ConnectionController {
  @override
  ConnectionInfo build() {
    ref.listen(vpnStatusProvider, (_, next) {
      if (next.value case final status?) _onStatus(status);
    });
    ref.listen(
      settingsControllerProvider.select((s) {
        final settings = s.value;
        return settings == null
            ? null
            : (
                settings.engine,
                settings.mode,
                settings.app.killSwitch,
                settings.app.onDemand,
                jsonEncode(settings.options),
              );
      }),
      (before, _) => _onSettings(before),
    );
    ref.listen(
      perAppControllerProvider.select((s) => s.value),
      (before, _) => _onSettings(before),
    );
    return const ConnectionInfo();
  }

  void _onStatus(VpnStatus status) {
    if (status == state.status) return;
    state = ConnectionInfo(status: status);
    if (status == VpnStatus.started) unawaited(_readActive());
  }

  /// The package remembers what it runs, so the app need not: this also
  /// works for a connection that was up before the app opened.
  Future<void> _readActive() async {
    final active = await ref.read(connectionRepositoryProvider).active();
    if (!ref.mounted || state.status != VpnStatus.started) return;
    state = ConnectionInfo(
      status: state.status,
      active: active,
      needsReconnect: state.needsReconnect,
    );
  }

  void _onSettings(Object? before) {
    if (before != null && state.isActive) state = state.changed();
  }

  /// Connects to the selected entries, replacing a running connection.
  Future<void> connect() async {
    final library = await ref.read(profilesControllerProvider.future);
    final entries = library.resolve(library.selected);
    if (entries.isEmpty) {
      throw const FormatException('Add a server first.');
    }
    final before = state;
    // The permission dialog and the port check come before the first event.
    state = const ConnectionInfo(status: VpnStatus.starting);
    try {
      await ref
          .read(connectionRepositoryProvider)
          .connect(entries, library.group);
    } catch (_) {
      state = before;
      rethrow;
    }
  }

  Future<void> disconnect() =>
      ref.read(connectionRepositoryProvider).disconnect();

  /// Makes [ids] the selection. A running connection moves over to it.
  Future<void> select(List<String> ids, [OutboundGroupType? group]) async {
    await ref
        .read(profilesControllerProvider.notifier)
        .change((l) => l.select(ids, group));
    if (state.isActive) await connect();
  }
}

/// Speed of the running connection; starts over with every connection.
@Riverpod(keepAlive: true)
class SpeedController extends _$SpeedController {
  @override
  SpeedHistory build() {
    final connected = ref.watch(
      connectionControllerProvider.select((c) => c.isConnected),
    );
    if (connected) {
      final subscription = ref
          .watch(connectionRepositoryProvider)
          .watchStats()
          .listen((stats) => state = state.add(stats));
      ref.onDispose(subscription.cancel);
    }
    return const SpeedHistory();
  }
}

/// Delay through the running connection: measured when it comes up, and on
/// request. Null while nothing is connected.
@Riverpod(keepAlive: true)
class ActiveDelayController extends _$ActiveDelayController {
  @override
  Future<int?> build() async {
    final connected = ref.watch(
      connectionControllerProvider.select((c) => c.isConnected),
    );
    return connected
        ? ref.watch(connectionRepositoryProvider).measureDelay()
        : null;
  }

  void measure() => ref.invalidateSelf();
}

/// Traffic of all connections, read again every few seconds while connected.
@riverpod
class TotalTrafficController extends _$TotalTrafficController {
  @override
  Future<TotalTraffic> build() async {
    final connected = ref.watch(
      connectionControllerProvider.select((c) => c.isConnected),
    );
    if (connected) {
      final timer = Timer(const Duration(seconds: 3), ref.invalidateSelf);
      ref.onDispose(timer.cancel);
    }
    await ref.watch(startupProvider.future);
    try {
      return await ref.watch(connectionRepositoryProvider).totalTraffic();
    } on V2rayBoxException {
      return const TotalTraffic();
    }
  }

  Future<void> reset() async {
    await ref.read(connectionRepositoryProvider).resetTotalTraffic();
    ref.invalidateSelf();
  }
}

/// The groups of the running connection. sing-box tests and switches members
/// by itself, so they are read again every few seconds.
@riverpod
class GroupsController extends _$GroupsController {
  @override
  Future<List<OutboundGroup>> build() async {
    final connected = ref.watch(
      connectionControllerProvider.select((c) => c.isConnected),
    );
    if (!connected) return const [];
    final timer = Timer(const Duration(seconds: 5), ref.invalidateSelf);
    ref.onDispose(timer.cancel);
    return ref.watch(connectionRepositoryProvider).groups();
  }

  Future<void> select(String group, String member) async {
    await ref.read(connectionRepositoryProvider).selectMember(group, member);
    ref.invalidateSelf();
  }

  Future<void> test(String group) async {
    await ref.read(connectionRepositoryProvider).testGroup(group);
    ref.invalidateSelf();
  }
}
