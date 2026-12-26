import 'dart:async';
import 'dart:io';
import 'dart:math';

import '../config/config_options.dart';
import '../config/test_config.dart';
import '../models/core_engine.dart';
import '../models/core_info.dart';
import '../models/v2ray_box_exception.dart';
import '../net/http_fetch.dart';
import '../platform/v2ray_box_platform.dart';
import '../profile/proxy_profile.dart';
import '../profile/proxy_protocol.dart';
import '../profile/transport_settings.dart';
import 'ping_result.dart';

/// Measures delays through an auxiliary core that opens one local port per
/// profile (`doc/dev/CONTRACT.md`, 4.3).
class PingEngine {
  /// Runs auxiliary cores on [_platform].
  PingEngine(this._platform);

  final V2rayBoxPlatform _platform;

  /// There is one auxiliary slot, so batches of all callers run in turn.
  Future<void> _slot = Future.value();

  /// Tests [profiles] and reports each delay through [onResult] as soon as it
  /// is known. The returned list has the order of [profiles].
  Future<List<int>> run(
    List<ProxyProfile> profiles, {
    required PingMode mode,
    required CoreEngine preferred,
    required ConfigOptions options,
    required Duration timeout,
    required int concurrency,
    void Function(int index, int delay)? onResult,
  }) async {
    final delays = List.filled(profiles.length, -1);
    void report(int index, int delay) {
      delays[index] = delay;
      onResult?.call(index, delay);
    }

    final info = mode == PingMode.real
        ? await _platform.getCoreInfo()
        : const CoreInfo();
    final byEngine = <CoreEngine?, List<int>>{};
    for (final (i, profile) in profiles.indexed) {
      (byEngine[_engineFor(profile, preferred, info)] ??= []).add(i);
    }

    final direct = byEngine.remove(null) ?? const [];
    await _forEach(direct, concurrency, (i) async {
      report(i, await tcpPing(profiles[i], timeout));
    });

    // The platform ends an auxiliary core after 120 s; stay well below.
    final rounds = max(1, 80000 ~/ max(1, timeout.inMilliseconds));
    final batchSize = min(100, concurrency * rounds);
    for (final MapEntry(key: engine, value: indexes) in byEngine.entries) {
      for (var start = 0; start < indexes.length; start += batchSize) {
        final batch = _Batch(
          engine!,
          options,
          timeout,
          concurrency,
          (i) => profiles[i],
          report,
        );
        await _exclusive(
          () => _runBatch(batch, [...indexes.skip(start).take(batchSize)]),
        );
      }
    }
    return delays;
  }

  Future<void> _exclusive(Future<void> Function() action) {
    final result = _slot.then((_) => action());
    _slot = result.catchError((_) {});
    return result;
  }

  static CoreEngine? _engineFor(
    ProxyProfile profile,
    CoreEngine preferred,
    CoreInfo info,
  ) {
    bool canRun(CoreEngine engine) =>
        info.supports(
          engine == CoreEngine.xray
              ? PlatformCapability.auxXray
              : PlatformCapability.auxSingbox,
        ) &&
        profile.supports(engine);
    return [preferred, ...CoreEngine.values].where(canRun).firstOrNull;
  }

  Future<void> _runBatch(_Batch batch, List<int> indexes) async {
    if (await _tryBatch(batch, indexes)) return;
    if (indexes.length == 1) {
      batch.report(indexes.single, -1);
      return;
    }
    // One bad profile keeps the whole core from starting: halve until it is
    // alone.
    final middle = indexes.length ~/ 2;
    await _runBatch(batch, indexes.sublist(0, middle));
    await _runBatch(batch, indexes.sublist(middle));
  }

  /// False when the core did not start with these profiles.
  Future<bool> _tryBatch(_Batch batch, List<int> indexes) async {
    final ports = await freePorts(indexes.length);
    final int handle;
    try {
      final config = buildTestConfig(
        batch.engine,
        [for (final i in indexes) batch.profileAt(i)],
        ports,
        batch.options,
        dataDirectory: await _platform.getDataDirectory(),
      );
      handle = await _startWhenFree(batch.engine, config);
    } on V2rayBoxException {
      return false;
    }
    try {
      if (!await _isOpen(ports.last, const Duration(seconds: 5))) return false;
      await _forEach(
        [for (final (at, _) in indexes.indexed) at],
        batch.concurrency,
        (at) async => batch.report(
          indexes[at],
          await httpDelay(
            batch.options.connectionTestUrl,
            localProxy(ports[at]),
            batch.timeout,
          ),
        ),
      );
      return true;
    } finally {
      try {
        await _platform.stopAuxCore(handle);
      } on V2rayBoxException {
        // Already gone, for example after the platform's own time limit.
      }
    }
  }

  /// Another Flutter engine of the same app may hold the slot for a moment.
  Future<int> _startWhenFree(CoreEngine engine, String config) async {
    for (var attempt = 0; ; attempt++) {
      try {
        return await _platform.startAuxCore(engine, config);
      } on V2rayBoxException catch (e) {
        if (e.code != V2rayBoxErrorCode.busy || attempt == 5) rethrow;
        await Future<void>.delayed(const Duration(seconds: 1));
      }
    }
  }

  static Future<bool> _isOpen(int port, Duration limit) async {
    final watch = Stopwatch()..start();
    while (watch.elapsed < limit) {
      try {
        (await Socket.connect(InternetAddress.loopbackIPv4, port)).destroy();
        return true;
      } on SocketException {
        await Future<void>.delayed(const Duration(milliseconds: 40));
      }
    }
    return false;
  }
}

class _Batch {
  const _Batch(
    this.engine,
    this.options,
    this.timeout,
    this.concurrency,
    this.profileAt,
    this.report,
  );

  final CoreEngine engine;
  final ConfigOptions options;
  final Duration timeout;
  final int concurrency;
  final ProxyProfile Function(int index) profileAt;
  final void Function(int index, int delay) report;
}

/// Runs [action] on every item, at most [limit] at a time.
Future<void> _forEach<T>(
  List<T> items,
  int limit,
  Future<void> Function(T item) action,
) async {
  final queue = items.iterator;
  Future<void> worker() async {
    while (queue.moveNext()) {
      await action(queue.current);
    }
  }

  await Future.wait([
    for (var i = 0; i < min(max(1, limit), items.length); i++) worker(),
  ]);
}

/// Milliseconds of one request for [url] through [proxy] (a `findProxy`
/// value), or -1.
Future<int> httpDelay(String url, String proxy, Duration timeout) async {
  final uri = Uri.tryParse(url);
  if (uri == null) return -1;
  final client = HttpClient()
    ..connectionTimeout = timeout
    ..findProxy = (_) => proxy;
  final watch = Stopwatch()..start();
  try {
    final response = await () async {
      final request = await client.getUrl(uri);
      request.followRedirects = false;
      return request.close();
    }().timeout(timeout);
    // A proxy reports its own failure to connect as 502 to 504.
    return response.statusCode < 400 ? watch.elapsedMilliseconds : -1;
  } on Exception {
    return -1;
  } finally {
    client.close(force: true);
  }
}

/// Whether [profile]'s first hop is reached over UDP only.
bool isUdpOnly(ProxyProfile profile) => switch (profile.protocol) {
  ProxyProtocol.hysteria ||
  ProxyProtocol.hysteria2 ||
  ProxyProtocol.tuic ||
  ProxyProtocol.wireguard => true,
  ProxyProtocol.masque => !profile.tls.alpn.contains('h2'),
  ProxyProtocol.naive =>
    profile.options[ProfileOption.naiveTransport] == 'quic',
  _ => const {
    TransportType.kcp,
    TransportType.quic,
  }.contains(profile.transport.type),
};

/// Milliseconds to open a TCP connection to the first hop of [profile], or -1.
/// Name resolution is not counted.
Future<int> tcpPing(ProxyProfile profile, Duration timeout) async {
  var hop = profile;
  while (hop.detour != null) {
    hop = hop.detour!;
  }
  if (hop.address.isEmpty || hop.port == 0 || isUdpOnly(hop)) return -1;
  try {
    final addresses = await InternetAddress.lookup(
      hop.address,
    ).timeout(timeout);
    final watch = Stopwatch()..start();
    final socket = await Socket.connect(
      addresses.first,
      hop.port,
      timeout: timeout,
    );
    socket.destroy();
    return watch.elapsedMilliseconds;
  } on Exception {
    return -1;
  }
}
