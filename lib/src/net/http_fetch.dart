import 'dart:io';
import 'dart:typed_data';

import '../models/v2ray_box_exception.dart';

/// Error code for a download that failed. Kept apart from
/// [V2rayBoxErrorCode], which lists what platforms report.
const networkErrorCode = 'network';

/// `findProxy` value for an HTTP proxy on this device, optionally with a
/// password.
String localProxy(int port, {String username = '', String password = ''}) =>
    username.isEmpty
    ? 'PROXY 127.0.0.1:$port'
    : 'PROXY $username:$password@127.0.0.1:$port';

/// Downloads [url]. [proxy] is a `findProxy` value; null connects directly.
///
/// Throws [V2rayBoxException] with [networkErrorCode], and never puts [url]
/// in the message: subscription addresses are secrets.
Future<(Uint8List, Map<String, String>)> httpFetch(
  Uri url, {
  required String userAgent,
  required Duration timeout,
  required int maxBytes,
  String? proxy,
}) async {
  if (!url.isScheme('https') && !url.isScheme('http')) {
    throw const V2rayBoxException(networkErrorCode, 'Not an http(s) address');
  }
  final client = HttpClient()
    ..userAgent = userAgent
    ..connectionTimeout = timeout
    ..findProxy = (_) => proxy ?? 'DIRECT';
  Future<(Uint8List, Map<String, String>)> run() async {
    final response = await (await client.getUrl(url)).close();
    if (response.statusCode != HttpStatus.ok) {
      throw V2rayBoxException(
        networkErrorCode,
        'The server answered with status ${response.statusCode}',
      );
    }
    final body = BytesBuilder(copy: false);
    await for (final chunk in response) {
      body.add(chunk);
      if (body.length > maxBytes) {
        throw const V2rayBoxException(networkErrorCode, 'The file is too big');
      }
    }
    final headers = <String, String>{};
    response.headers.forEach((name, values) => headers[name] = values.first);
    return (body.takeBytes(), headers);
  }

  try {
    return await run().timeout(
      timeout,
      onTimeout: () => throw const V2rayBoxException(
        networkErrorCode,
        'The server did not answer in time',
      ),
    );
  } on IOException catch (e) {
    throw V2rayBoxException(networkErrorCode, switch (e) {
      SocketException(:final message) => 'Cannot connect: $message',
      TlsException(:final message) => 'TLS failed: $message',
      _ => 'Download failed',
    });
  } finally {
    client.close(force: true);
  }
}

/// [count] different TCP ports that are free on loopback right now.
Future<List<int>> freePorts(int count) async {
  // All stay bound until the last one is known, so none comes up twice.
  final sockets = [
    for (var i = 0; i < count; i++)
      await ServerSocket.bind(InternetAddress.loopbackIPv4, 0),
  ];
  final ports = [for (final socket in sockets) socket.port];
  for (final socket in sockets) {
    await socket.close();
  }
  return ports;
}
