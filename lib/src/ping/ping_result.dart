import '../profile/proxy_profile.dart';

/// What a delay test measures.
enum PingMode {
  /// Time to open a TCP connection to the server. Quick, but says nothing
  /// about whether the proxy works, and cannot test UDP-based protocols.
  tcp,

  /// Time of an HTTP request through the proxy.
  real,
}

/// Outcome of one delay test.
class PingResult {
  /// Creates a result.
  const PingResult({
    required this.profile,
    required this.delay,
    this.link = '',
  });

  /// The tested profile.
  final ProxyProfile profile;

  /// The link given to `ping` or `pingAll`; empty for profiles tested without
  /// one.
  final String link;

  /// Milliseconds, or -1 when the test failed.
  final int delay;

  /// Whether the server answered.
  bool get isReachable => delay >= 0;

  @override
  String toString() => 'PingResult(${profile.name}, $delay)';
}
