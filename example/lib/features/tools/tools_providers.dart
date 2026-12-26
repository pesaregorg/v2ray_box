import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../core/data/v2ray_box_provider.dart';
import 'data/box_logs_repository.dart';
import 'domain/logs_repository.dart';

part 'tools_providers.g.dart';

@Riverpod(keepAlive: true)
LogsRepository logsRepository(Ref ref) =>
    BoxLogsRepository(ref.watch(v2rayBoxProvider));
