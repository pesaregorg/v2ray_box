import 'dart:io';

/// Checks for values typed by the user. Each returns the problem in words, or
/// null when the value is fine.
abstract final class SettingRules {
  static String? port(String text) {
    final port = int.tryParse(text);
    return port == null || port < 0 || port > 65535 || (port > 0 && port < 1024)
        ? 'Enter a number from 1024 to 65535, or 0 for a free port.'
        : null;
  }

  static String? number(String text, int min, int max) {
    final n = int.tryParse(text);
    return n == null || n < min || n > max
        ? 'Enter a number from $min to $max.'
        : null;
  }

  /// `50-100`, or a single number.
  static String? range(String text) {
    final m = RegExp(r'^(\d{1,5})(?:-(\d{1,5}))?$').firstMatch(text);
    if (m == null) return 'Enter a range such as 10-20.';
    final from = int.parse(m[1]!);
    return m[2] != null && int.parse(m[2]!) < from
        ? 'The second number must not be smaller.'
        : null;
  }

  /// A DNS server: `8.8.8.8`, `tcp://...`, `tls://...` or `https://...`.
  /// [ipOnly] refuses host names, which this server would have to resolve
  /// with itself.
  static String? dns(String text, {bool ipOnly = false}) {
    const schemes = {'tcp', 'tls', 'https'};
    final uri = Uri.tryParse(text.contains('://') ? text : 'udp://$text');
    if (uri == null || uri.host.isEmpty) return 'Enter a DNS server.';
    if (uri.scheme != 'udp' && !schemes.contains(uri.scheme)) {
      return 'Use an address, tcp://, tls:// or https://.';
    }
    final isIp = InternetAddress.tryParse(uri.host) != null;
    if (!isIp && (ipOnly || uri.scheme == 'udp')) {
      return 'Enter an IP address, not a name.';
    }
    return null;
  }

  static String? httpsUrl(String text) {
    final uri = Uri.tryParse(text);
    return uri == null || uri.scheme != 'https' || uri.host.isEmpty
        ? 'Enter an address that starts with https://.'
        : null;
  }
}
