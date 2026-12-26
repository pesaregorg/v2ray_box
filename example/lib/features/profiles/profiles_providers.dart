import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../core/data/v2ray_box_provider.dart';
import 'data/box_profiles_repository.dart';
import 'domain/profiles_repository.dart';

part 'profiles_providers.g.dart';

@Riverpod(keepAlive: true)
ProfilesRepository profilesRepository(Ref ref) => BoxProfilesRepository(
  ref.watch(v2rayBoxProvider),
  ref.watch(preferencesProvider),
);
