import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:v2ray_box/v2ray_box.dart';
import 'package:v2ray_box_example/core/data/v2ray_box_provider.dart';

const uuid = '5783a3e7-e373-51cd-8642-c83782b807c5';

String vless(String name, {String host = '192.0.2.1', int port = 443}) =>
    'vless://$uuid@$host:$port?encryption=none&type=ws&security=tls'
    '&sni=example.com#$name';

/// Runs on sing-box only.
const tuic = 'tuic://$uuid:pw@192.0.2.9:443?sni=example.com&alpn=h3#Tuic';

/// Puts empty preferences in place. Call it in `setUp`.
void useEmptyPreferences() => SharedPreferencesAsyncPlatform.instance =
    InMemorySharedPreferencesAsync.empty();

/// The real app on top of [platform].
List<Override> overridesFor(V2rayBoxPlatform platform) => [
  v2rayBoxProvider.overrideWithValue(V2rayBox.forPlatform(platform)),
];

ProviderContainer containerFor(V2rayBoxPlatform platform) =>
    ProviderContainer.test(
      overrides: overridesFor(platform),
      retry: (_, _) => null,
    );
