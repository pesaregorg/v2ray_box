import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../core/data/v2ray_box_provider.dart';
import 'data/box_connection_repository.dart';
import 'domain/connection_repository.dart';

part 'connection_providers.g.dart';

@Riverpod(keepAlive: true)
ConnectionRepository connectionRepository(Ref ref) =>
    BoxConnectionRepository(ref.watch(v2rayBoxProvider));
