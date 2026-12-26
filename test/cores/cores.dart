/// Runs the real cores: checks generated configurations and carries traffic
/// between two instances on loopback.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:v2ray_box/v2ray_box.dart';

// Absolute, because the cores are started with their own working directory.
final _directory = Directory(
  Platform.environment['V2RAY_BOX_CORES_DIR'] ?? '.cores/darwin-arm64',
).absolute;

String corePath(CoreEngine engine) =>
    '${_directory.path}/${engine == CoreEngine.xray ? 'xray' : 'sing-box'}';

/// Why core-backed tests cannot run, or null when they can.
final String? coresMissing =
    CoreEngine.values.every((e) => File(corePath(e)).existsSync())
    ? null
    : 'no core binaries in ${_directory.path}; set V2RAY_BOX_CORES_DIR';

Future<ProcessResult> _run(CoreEngine engine, List<String> args) =>
    Process.run(corePath(engine), args);

/// Output of a core's own key generator as `label: value` pairs.
Future<Map<String, String>> generate(
  CoreEngine engine,
  List<String> args,
) async {
  final result = await _run(engine, args);
  return {
    for (final line in const LineSplitter().convert('${result.stdout}'))
      if (line.contains(':'))
        line.substring(0, line.indexOf(':')).trim(): line
            .substring(line.indexOf(':') + 1)
            .trim(),
  };
}

/// The core's complaint about [config], or '' when it is accepted. Any
/// sing-box warning counts as a complaint.
Future<String> checkConfig(CoreEngine engine, String config) async {
  final singbox = engine == CoreEngine.singbox;
  final process = await Process.start(
    corePath(engine),
    singbox
        ? ['check', '-c', 'stdin', '--disable-color']
        : ['run', '-test', '-c', 'stdin:'],
  );
  final output = StringBuffer();
  final done = Future.wait([
    process.stdout.transform(utf8.decoder).forEach(output.write),
    process.stderr.transform(utf8.decoder).forEach(output.write),
  ]);
  process.stdin.write(config);
  await process.stdin.close();
  final code = await process.exitCode;
  await done;
  final text = '$output';
  if (code != 0) return text;
  if (Platform.environment['V2RAY_BOX_CORE_LOG'] case final path?) {
    await File(path).writeAsString(text, mode: FileMode.append);
  }
  return singbox && text.contains(RegExp('WARN|deprecated')) ? text : '';
}

Future<int> freePort() async {
  final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final port = socket.port;
  await socket.close();
  return port;
}

/// A core running [config] until [stop].
class RunningCore {
  RunningCore._(this._process, this._workDir);

  final Process _process;
  final Directory _workDir;
  final StringBuffer _log = StringBuffer();
  var _exited = false;

  String get log => '$_log';

  static Future<RunningCore> start(
    CoreEngine engine,
    String config, {
    List<int> waitFor = const [],
  }) async {
    final workDir = await Directory.systemTemp.createTemp('v2ray_box_test');
    final process = await Process.start(
      corePath(engine),
      engine == CoreEngine.singbox
          ? ['run', '-c', 'stdin', '--disable-color', '-D', workDir.path]
          : ['run', '-c', 'stdin:'],
    );
    final core = RunningCore._(process, workDir);
    unawaited(process.exitCode.then((_) => core._exited = true));
    for (final stream in [process.stdout, process.stderr]) {
      stream
          .transform(const Utf8Decoder(allowMalformed: true))
          .listen(core._log.write);
    }
    process.stdin.write(config);
    await process.stdin.close();
    for (final port in waitFor) {
      if (!await core._waitForPort(port)) {
        await core.stop();
        throw StateError('${engine.value} did not open $port:\n${core.log}');
      }
    }
    return core;
  }

  Future<bool> _waitForPort(int port) async {
    for (var i = 0; i < 100 && !_exited; i++) {
      try {
        (await Socket.connect('127.0.0.1', port)).destroy();
        return true;
      } on SocketException {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    }
    return false;
  }

  Future<void> stop() async {
    _process.kill();
    await _process.exitCode.timeout(
      const Duration(seconds: 5),
      onTimeout: () {
        _process.kill(ProcessSignal.sigkill);
        return -1;
      },
    );
    await _workDir.delete(recursive: true);
  }
}

/// The page behind the test servers. Clients ask for [host], a name only the
/// server side can turn into an address, so an answer proves that the request
/// went through the server.
class TestSite {
  TestSite._(this._server);

  static const host = 'page.test';
  static const body = 'through the proxy';

  final HttpServer _server;

  int get port => _server.port;

  static Future<TestSite> start() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) {
      request.response.write(body);
      request.response.close();
    });
    return TestSite._(server);
  }

  Future<void> stop() => _server.close(force: true);
}

/// Fetches the test page through the HTTP proxy on [port]. Returns the body,
/// or a description of what went wrong.
Future<String> fetchThrough(
  int port, {
  String credentials = '',
  String host = TestSite.host,
}) async {
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 5)
    ..findProxy = (_) =>
        'PROXY ${credentials.isEmpty ? '' : '$credentials@'}127.0.0.1:$port';
  try {
    final request = await client.getUrl(Uri.http(host, '/'));
    final response = await request.close().timeout(const Duration(seconds: 8));
    return await response.transform(utf8.decoder).join();
  } on Object catch (e) {
    return 'failed: $e';
  } finally {
    client.close(force: true);
  }
}

/// An Xray server with [inbounds] that sends everything to [site].
String xrayServer(List<Map<String, Object?>> inbounds, TestSite site) =>
    jsonEncode({
      'log': {'logLevel': 'debug'},
      'inbounds': inbounds,
      'outbounds': [
        {
          'protocol': 'freedom',
          'settings': {
            'redirect': '127.0.0.1:${site.port}',
            'firewall': [
              {'action': 'allow'},
            ],
          },
        },
      ],
    });

/// A sing-box server with [inbounds] that sends everything to [site].
String singboxServer(
  List<Map<String, Object?>> inbounds,
  TestSite site, {
  List<Map<String, Object?>> endpoints = const [],
}) => jsonEncode({
  'log': {'level': 'debug'},
  'inbounds': inbounds,
  if (endpoints.isNotEmpty) 'endpoints': endpoints,
  'outbounds': [
    {'type': 'direct', 'tag': 'direct'},
  ],
  'route': {
    'rules': [
      {
        'action': 'route',
        'outbound': 'direct',
        'override_address': '127.0.0.1',
        'override_port': site.port,
      },
    ],
  },
});
