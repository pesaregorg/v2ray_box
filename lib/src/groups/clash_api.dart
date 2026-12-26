import 'dart:convert';
import 'dart:io';

import '../models/start_request.dart';
import '../models/v2ray_box_exception.dart';
import 'outbound_group.dart';

/// Client of the Clash API that sing-box serves on loopback.
class ClashApi {
  /// Talks to the endpoint in [_stats].
  ClashApi(this._stats);

  final StatsSpec _stats;

  Future<Map<String, dynamic>> _call(
    String method,
    List<String> path, {
    Map<String, String>? query,
    Object? body,
    Duration timeout = const Duration(seconds: 5),
  }) async {
    final client = HttpClient()
      ..connectionTimeout = timeout
      ..findProxy = (_) => 'DIRECT';
    try {
      final base = Uri.parse('http://${_stats.address}');
      final request = await client.openUrl(
        method,
        base.replace(pathSegments: path, queryParameters: query),
      );
      request.headers.set('Authorization', 'Bearer ${_stats.secret ?? ''}');
      if (body != null) {
        request.headers.contentType = ContentType.json;
        request.write(jsonEncode(body));
      }
      final response = await request.close().timeout(timeout);
      final text = await response.transform(utf8.decoder).join();
      if (response.statusCode >= 400) {
        throw V2rayBoxException(
          V2rayBoxErrorCode.unsupported,
          'sing-box refused: $text',
        );
      }
      return text.isEmpty ? const {} : jsonDecode(text) as Map<String, dynamic>;
    } on SocketException {
      throw const V2rayBoxException(
        V2rayBoxErrorCode.startFailed,
        'sing-box is not running',
      );
    } finally {
      client.close(force: true);
    }
  }

  /// The groups; [nameOf] turns a member's tag into a display name.
  Future<List<OutboundGroup>> groups(String Function(String tag) nameOf) async {
    final proxies =
        (await _call('GET', ['proxies']))['proxies'] as Map<String, dynamic>;
    return [
      for (final MapEntry(key: tag, value: group as Map) in proxies.entries)
        // GLOBAL is a compatibility entry of the API, not a real group.
        if (group['all'] is List && tag != 'GLOBAL')
          OutboundGroup(
            tag: tag,
            type: '${group['type']}',
            selected: '${group['now'] ?? ''}',
            items: [
              for (final member in (group['all'] as List).cast<String>())
                _item(member, proxies[member] as Map?, nameOf),
            ],
          ),
    ];
  }

  static OutboundGroupItem _item(
    String tag,
    Map<dynamic, dynamic>? proxy,
    String Function(String tag) nameOf,
  ) {
    final history = proxy?['history'] as List? ?? const [];
    final delay = history.isEmpty
        ? 0
        : (history.last as Map)['delay'] as int? ?? 0;
    return OutboundGroupItem(
      tag: tag,
      name: nameOf(tag),
      type: '${proxy?['type'] ?? ''}',
      delay: delay > 0 ? delay : -1,
    );
  }

  /// Makes the selector [group] use [tag].
  Future<void> select(String group, String tag) =>
      _call('PUT', ['proxies', group], body: {'name': tag});

  /// Measures the delay of every member of [group] with a request for [url].
  ///
  /// sing-box answers with an empty object while it is already testing the
  /// group (it does so by itself right after the start), and also when no
  /// member answered. The request is therefore repeated for as long as one
  /// test can take.
  Future<void> test(String group, String url) async {
    final clock = Stopwatch()..start();
    while (true) {
      final delays = await _call(
        'GET',
        ['group', group, 'delay'],
        query: {'url': url, 'timeout': '5000'},
        timeout: const Duration(seconds: 20),
      );
      if (delays.isNotEmpty || clock.elapsed > const Duration(seconds: 6)) {
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
  }
}
