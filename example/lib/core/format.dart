import 'v2ray_box_types.dart';

/// `12.3 MB`
String formatBytes(int bytes) => VpnStats.formatBytes(bytes);

/// `1:02:03` or `02:03`
String formatDuration(Duration d) {
  String two(int n) => n.toString().padLeft(2, '0');
  final minutes = '${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
  return d.inHours == 0 ? minutes : '${d.inHours}:$minutes';
}

/// `2026-12-26`
String formatDate(DateTime date) =>
    date.toLocal().toIso8601String().substring(0, 10);

/// `just now`, `5 min ago`, `3 h ago`, `2 days ago`
String formatAgo(DateTime time, DateTime now) {
  final d = now.difference(time);
  if (d.inMinutes < 1) return 'just now';
  if (d.inHours < 1) return '${d.inMinutes} min ago';
  if (d.inDays < 1) return '${d.inHours} h ago';
  return d.inDays == 1 ? 'yesterday' : '${d.inDays} days ago';
}
