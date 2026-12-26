import 'dart:math';

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/v2ray_box_types.dart';
import '../../settings/presentation/settings_controller.dart';
import '../domain/import_content.dart';
import '../domain/profile_library.dart';
import '../domain/saved_profile.dart';
import '../domain/saved_subscription.dart';
import '../profiles_providers.dart';

part 'profiles_controller.g.dart';

/// The profile list. The rules are in [ProfileLibrary]; this class adds what
/// needs the outside: storage, downloads, new ids.
@Riverpod(keepAlive: true)
class ProfilesController extends _$ProfilesController {
  @override
  Future<ProfileLibrary> build() =>
      ref.watch(profilesRepositoryProvider).load();

  Future<void> change(ProfileLibrary Function(ProfileLibrary) change) async {
    final library = change(await future);
    state = AsyncData(library);
    await ref.read(profilesRepositoryProvider).save(library);
  }

  /// Adds whatever [text] is and says what was added.
  Future<String> import(String text) async {
    switch (parseImport(text)) {
      case ImportedSubscription(:final url):
        final count = await _download(
          SavedSubscription(id: _newId(), url: url, title: Uri.parse(url).host),
          useProviderTitle: true,
        );
        return 'Subscription added with ${_servers(count)}';
      case ImportedConfig(:final name, :final config):
        await change(
          (l) => l.add([ConfigEntry(id: _newId(), name: name, config: config)]),
        );
        return 'Configuration added';
      case ImportedServers(:final servers):
        await change(
          (l) => l.add([
            for (final s in servers) ServerEntry(id: _newId(), profile: s),
          ]),
        );
        return '${_servers(servers.length)} added';
    }
  }

  Future<void> refreshSubscription(String id) async {
    final library = await future;
    await _download(library.subscriptions.firstWhere((s) => s.id == id));
  }

  Future<int> _download(
    SavedSubscription subscription, {
    bool useProviderTitle = false,
  }) async {
    final settings = await ref.read(settingsControllerProvider.future);
    final fetched = await ref
        .read(profilesRepositoryProvider)
        .fetchSubscription(
          subscription.url,
          throughProxy: settings.app.subscriptionsThroughProxy,
        );
    if (fetched.profiles.isEmpty) {
      // An error page or an ended plan must not empty the list.
      throw const FormatException('The subscription has no usable servers.');
    }
    final named = useProviderTitle && fetched.title != null
        ? subscription.renamed(fetched.title!)
        : subscription;
    await change(
      (l) => l.withSubscription(
        named.updated(fetched, DateTime.now()),
        fetched.profiles,
        _newId,
      ),
    );
    return fetched.profiles.length;
  }

  static String _servers(int n) => n == 1 ? '1 server' : '$n servers';

  static final _random = Random.secure();

  static String _newId() => [
    for (var i = 0; i < 4; i++)
      _random.nextInt(1 << 16).toRadixString(16).padLeft(4, '0'),
  ].join();
}

/// Progress and live results of a delay test.
class DelayTest {
  const DelayTest({
    this.pending = const {},
    this.total = 0,
    this.live = const {},
  });

  /// Entries still waiting for a result.
  final Set<String> pending;

  /// Entries in this run.
  final int total;

  /// Results of this run by entry id. They reach the library at the end.
  final Map<String, int> live;

  bool get isRunning => pending.isNotEmpty;
}

/// Runs delay tests, one at a time: the plugin has a single slot for them.
@Riverpod(keepAlive: true)
class DelayTestController extends _$DelayTestController {
  @override
  DelayTest build() => const DelayTest();

  Future<void> run(Iterable<SavedProfile> entries, PingMode mode) async {
    if (state.isRunning) {
      throw const V2rayBoxException(V2rayBoxErrorCode.busy);
    }
    final library = await ref.read(profilesControllerProvider.future);
    final servers = library
        .resolve(entries.toList())
        .whereType<ServerEntry>()
        .toList();
    if (servers.isEmpty) return;
    state = DelayTest(
      pending: {for (final s in servers) s.id},
      total: servers.length,
    );
    final results = <String, int>{};
    try {
      final events = ref
          .read(profilesRepositoryProvider)
          .testDelays(servers, mode);
      await for (final (:id, :delay) in events) {
        results[id] = delay;
        state = DelayTest(
          pending: {...state.pending}..remove(id),
          total: state.total,
          live: {...results},
        );
      }
    } finally {
      await ref
          .read(profilesControllerProvider.notifier)
          .change((l) => l.withDelays(results));
      state = const DelayTest();
    }
  }
}
