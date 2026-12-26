import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:v2ray_box/v2ray_box.dart';

part 'v2ray_box_provider.g.dart';

/// The plugin. Tests override this with `V2rayBox.forPlatform(fake)`.
@Riverpod(keepAlive: true)
V2rayBox v2rayBox(Ref ref) => V2rayBox();

/// Storage for what belongs to the app: profiles, subscriptions, theme.
@Riverpod(keepAlive: true)
SharedPreferencesAsync preferences(Ref ref) => SharedPreferencesAsync();
