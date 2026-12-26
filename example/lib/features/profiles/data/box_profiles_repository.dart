import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:v2ray_box/v2ray_box.dart';

import '../domain/profile_library.dart';
import '../domain/profiles_repository.dart';
import '../domain/saved_profile.dart';

/// [ProfilesRepository] over the plugin and the app's preferences.
class BoxProfilesRepository implements ProfilesRepository {
  BoxProfilesRepository(this._box, this._preferences);

  static const _key = 'library';

  final V2rayBox _box;
  final SharedPreferencesAsync _preferences;

  // ponytail: the whole list is one JSON text, rewritten on every change. Fine
  // for some thousand servers; a database when an app needs more.
  @override
  Future<ProfileLibrary> load() async {
    final saved = await _preferences.getString(_key);
    return saved == null
        ? const ProfileLibrary()
        : ProfileLibrary.fromJson(jsonDecode(saved) as Map<String, dynamic>);
  }

  @override
  Future<void> save(ProfileLibrary library) =>
      _preferences.setString(_key, jsonEncode(library.toJson()));

  @override
  Future<Subscription> fetchSubscription(
    String url, {
    required bool throughProxy,
  }) => _box.fetchSubscription(url, throughProxy: throughProxy);

  @override
  Stream<({String id, int delay})> testDelays(
    List<ServerEntry> servers,
    PingMode mode,
  ) {
    final results = StreamController<({String id, int delay})>();
    // Two entries can hold equal profiles, so the result is matched by object.
    final ids = Map<ProxyProfile, String>.identity();
    for (final server in servers) {
      ids[server.namedProfile] = server.id;
    }
    final subscription = _box.watchPingResults().listen((result) {
      final id = ids[result.profile];
      if (id != null) results.add((id: id, delay: result.delay));
    });
    unawaited(
      _box
          .pingProfiles(ids.keys.toList(), mode: mode)
          .then<void>((_) {}, onError: results.addError)
          // The last result is still on its way to the listener.
          .then((_) => Future<void>.delayed(Duration.zero))
          .whenComplete(() async {
            await subscription.cancel();
            await results.close();
          }),
    );
    return results.stream;
  }

  @override
  String buildConfig(
    List<SavedProfile> entries,
    CoreEngine engine,
    OutboundGroupType group,
  ) {
    final config = switch (entries) {
      [ConfigEntry(:final config)] => config,
      _ => _box.buildConfig(
        [for (final e in entries.whereType<ServerEntry>()) e.namedProfile],
        engine: engine,
        group: group,
      ),
    };
    return const JsonEncoder.withIndent('  ').convert(jsonDecode(config));
  }

  @override
  Future<String> checkConfig(String config, {CoreEngine? engine}) =>
      _box.checkConfigJson(config, engine: engine);
}
