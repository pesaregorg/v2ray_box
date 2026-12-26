import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../core/data/v2ray_box_provider.dart';
import 'data/box_settings_repository.dart';
import 'domain/settings_repository.dart';

part 'settings_providers.g.dart';

@Riverpod(keepAlive: true)
SettingsRepository settingsRepository(Ref ref) => BoxSettingsRepository(
  ref.watch(v2rayBoxProvider),
  ref.watch(preferencesProvider),
);
