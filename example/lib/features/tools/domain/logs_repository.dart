/// The log of the cores and the service.
abstract interface class LogsRepository {
  /// The latest lines, oldest first.
  Future<List<String>> latest();

  /// Lines as they are written; null when the log was cleared.
  Stream<String?> watch();

  Future<void> clear();
}
