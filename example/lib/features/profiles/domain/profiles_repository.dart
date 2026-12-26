import '../../../core/v2ray_box_types.dart';
import 'profile_library.dart';
import 'saved_profile.dart';

/// Storage of the profile list, and what the plugin can do with profiles that
/// are not connected.
abstract interface class ProfilesRepository {
  Future<ProfileLibrary> load();

  Future<void> save(ProfileLibrary library);

  /// Downloads a subscription, through the running connection when
  /// [throughProxy] is true and there is one.
  Future<Subscription> fetchSubscription(
    String url, {
    required bool throughProxy,
  });

  /// Measures the delay of [servers]; one event per server, as it finishes.
  Stream<({String id, int delay})> testDelays(
    List<ServerEntry> servers,
    PingMode mode,
  );

  /// The core configuration a connection to [entries] would run, as indented
  /// JSON.
  String buildConfig(
    List<SavedProfile> entries,
    CoreEngine engine,
    OutboundGroupType group,
  );

  /// Lets the core check [config]; an empty string means it is valid.
  Future<String> checkConfig(String config, {CoreEngine? engine});
}
