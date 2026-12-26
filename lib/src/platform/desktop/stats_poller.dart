import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../models/start_request.dart';
import '../../models/vpn_stats.dart';

/// Reads the traffic counters of a running core once per second.
class StatsPoller {
  /// Starts at once. [onSample] also gets the bytes sent and received since
  /// the previous sample.
  StatsPoller(this._spec, this._onSample) {
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _poll());
  }

  final StatsSpec _spec;
  final void Function(VpnStats stats, int sent, int received) _onSample;
  final _client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 2)
    ..findProxy = null;
  final _clock = Stopwatch()..start();
  late final Timer _timer;
  var _polling = false;
  var _stopped = false;
  var _lastTime = Duration.zero;
  var _lastUp = 0;
  var _lastDown = 0;

  /// Ends the polling; no sample arrives after this.
  void stop() {
    _stopped = true;
    _timer.cancel();
    _client.close(force: true);
  }

  Future<void> _poll() async {
    if (_polling) return;
    _polling = true;
    try {
      final (:up, :down, :connections) = await _read().timeout(
        const Duration(seconds: 5),
      );
      if (_stopped) return;
      final now = _clock.elapsed;
      final seconds = (now - _lastTime).inMicroseconds / 1e6;
      // A counter that went back was reset by the core.
      final sent = up < _lastUp ? up : up - _lastUp;
      final received = down < _lastDown ? down : down - _lastDown;
      _lastTime = now;
      _lastUp = up;
      _lastDown = down;
      _onSample(
        VpnStats(
          connectionsIn: connections,
          connectionsOut: connections,
          uplink: (sent / seconds).round(),
          downlink: (received / seconds).round(),
          uplinkTotal: up,
          downlinkTotal: down,
        ),
        sent,
        received,
      );
    } on Object {
      // No sample is better than a wrong one.
    } finally {
      _polling = false;
    }
  }

  Future<({int up, int down, int connections})> _read() async {
    final clash = _spec.type == StatsSpec.typeClash;
    final request = await _client.getUrl(
      Uri.parse(
        'http://${_spec.address}${clash ? '/connections' : '/debug/vars'}',
      ),
    );
    if (_spec.secret case final secret? when secret.isNotEmpty) {
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $secret');
    }
    final response = await request.close();
    final body = await response.transform(utf8.decoder).join();
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException('status ${response.statusCode}');
    }
    final json = jsonDecode(body) as Map<String, dynamic>;
    if (clash) {
      return (
        up: json['uploadTotal'] as int,
        down: json['downloadTotal'] as int,
        connections: (json['connections'] as List?)?.length ?? 0,
      );
    }
    // An outbound is listed once it has carried something.
    final outbounds = (json['stats'] as Map)['outbound'] as Map? ?? const {};
    int sum(String direction) => [
      for (final tag in _spec.outboundTags)
        (outbounds[tag] as Map?)?[direction] as int? ?? 0,
    ].fold(0, (a, b) => a + b);
    return (up: sum('uplink'), down: sum('downlink'), connections: 0);
  }
}
