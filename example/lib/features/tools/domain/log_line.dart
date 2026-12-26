import '../../../core/v2ray_box_types.dart';

/// One line of the log with its level.
class LogLine {
  const LogLine(this.text, this.level);

  /// Reads the level out of a line of either core:
  /// `2026/12/26 10:00:00 [Warning] ...` or
  /// `+0330 2026-12-26 10:00:00 WARN[0003] ...`. Lines without one, such as
  /// those of the service itself, count as [LogLevel.info].
  factory LogLine.parse(String raw) {
    final text = raw.replaceAll(_colors, '').trimRight();
    final word = _level.firstMatch(text)?[1]?.toLowerCase();
    return LogLine(text, switch (word) {
      'debug' || 'trace' => LogLevel.debug,
      'warn' || 'warning' => LogLevel.warning,
      'error' || 'fatal' || 'panic' => LogLevel.error,
      _ => LogLevel.info,
    });
  }

  static final _colors = RegExp('\x1B\\[[0-9;]*m');

  static final _level = RegExp(
    r'(?:^|\s)\[?(trace|debug|info|warn|warning|error|fatal|panic)(?:\]|\[|:|\s)',
    caseSensitive: false,
  );

  final String text;
  final LogLevel level;
}
