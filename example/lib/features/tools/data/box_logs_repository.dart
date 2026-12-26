import 'package:v2ray_box/v2ray_box.dart';

import '../domain/logs_repository.dart';

/// [LogsRepository] over the plugin.
class BoxLogsRepository implements LogsRepository {
  BoxLogsRepository(this._box);

  final V2rayBox _box;

  @override
  Future<List<String>> latest() => _box.getLogs();

  @override
  Stream<String?> watch() =>
      _box.watchLogs().map((e) => e.cleared ? null : e.message);

  @override
  Future<void> clear() => _box.clearLogs();
}
