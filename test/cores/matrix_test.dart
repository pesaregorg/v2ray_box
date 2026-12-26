@Timeout(Duration(minutes: 5))
library;

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:v2ray_box/src/config/config_builder.dart';
import 'package:v2ray_box/src/config/connection_spec.dart';
import 'package:v2ray_box/v2ray_box.dart';

import 'cores.dart';
import 'keys.dart';
import 'matrix.dart';

/// Sends a request through a client for [c] on [engine] to a server on
/// [serverEngine]. Returns null on success, else what went wrong.
Future<String?> _carry(
  Combination c,
  CoreEngine engine,
  CoreEngine serverEngine,
  ProxyProfile Function(int port) profileFor,
  TestSite site,
) async {
  final port = await freePort();
  final String config;
  if (serverEngine == CoreEngine.xray) {
    config = xrayServer([
      {...c.xrayServer!, 'listen': '127.0.0.1', 'port': port},
    ], site);
  } else {
    final server = {...c.singboxServer!, 'tag': 'in', 'listen_port': port};
    final endpoint = server['type'] == 'wireguard';
    config = singboxServer(
      endpoint
          ? const []
          : [
              {...server, 'listen': '127.0.0.1'},
            ],
      site,
      endpoints: endpoint ? [server] : const [],
    );
  }
  final server = await RunningCore.start(
    serverEngine,
    config,
    waitFor: c.isUdp ? const [] : [port],
  );
  RunningCore? client;
  try {
    if (c.isUdp) await Future<void>.delayed(const Duration(milliseconds: 400));
    final spec = ConnectionSpec(
      engine: engine,
      mode: VpnMode.proxy,
      platform: TargetPlatform.macOS,
      profiles: [profileFor(port)],
      options: c.options.copyWith(logLevel: LogLevel.debug),
      socksPort: await freePort(),
      httpPort: await freePort(),
      statsPort: await freePort(),
      secret: 'secret',
    );
    final local = engine == CoreEngine.xray ? spec.httpPort : spec.socksPort;
    client = await RunningCore.start(
      engine,
      buildStartRequest(spec).config,
      waitFor: [local],
    );
    final body = await fetchThrough(local, host: c.fetchHost);
    final warned =
        engine == CoreEngine.singbox && client.log.contains('deprecated');
    if (body == TestSite.body && !warned) return null;
    String tail(String s) => s.length > 1500 ? s.substring(s.length - 1500) : s;
    return '$body\n--- client\n${tail(client.log)}\n'
        '--- server\n${tail(server.log)}';
  } finally {
    await client?.stop();
    await server.stop();
  }
}

const _directHop = ProxyProfile(
  protocol: ProxyProtocol.custom,
  address: '',
  port: 0,
  rawEngine: CoreEngine.singbox,
  rawOutbound: {'type': 'direct', 'connect_timeout': '5s'},
);

void main() {
  final results = <String>[];

  group('protocol matrix', skip: coresMissing, () {
    late TestKeys keys;
    late TestSite site;
    setUpAll(() async {
      keys = await TestKeys.create();
      site = await TestSite.start();
    });
    tearDownAll(() async {
      await site.stop();
      await keys.dispose();
      printOnFailure(results.join('\n'));
      final report = Platform.environment['V2RAY_BOX_MATRIX_REPORT'];
      if (report != null) await File(report).writeAsString(results.join('\n'));
    });

    test('every combination is accepted and carries traffic', () async {
      final only = Platform.environment['V2RAY_BOX_MATRIX_ONLY'];
      final failures = <String>[];
      for (final c in buildMatrix(keys)) {
        if (only != null && !c.name.contains(only)) continue;
        for (final engine in CoreEngine.values) {
          ProxyProfile parse(int port) => ProxyProfile.parse(
            c.link
                .replaceAll('{port}', '$port')
                .replaceAll(
                  '{tls}',
                  // Only sing-box can skip verification, only Xray can pin
                  // the certificate.
                  'security=tls&sni=$serverName&${engine == CoreEngine.xray ? 'pcs=${keys.certificateSha256}' : 'insecure=1'}',
                ),
          );
          // On macOS sing-box connects WireGuard's socket in a way that cannot
          // reach the same host; any detour uses an ordinary socket.
          ProxyProfile profileFor(int port) =>
              c.name == 'wireguard' && engine == CoreEngine.singbox
              ? parse(port).copyWith(detour: _directHop)
              : parse(port);
          final profile = profileFor(12345);
          final reason = profile.unsupportedReason(engine);
          if (reason != null) {
            results.add('${c.name} | ${engine.value} | unsupported: $reason');
            continue;
          }
          final config = buildStartRequest(
            ConnectionSpec(
              engine: engine,
              mode: VpnMode.proxy,
              platform: TargetPlatform.macOS,
              profiles: [profile],
              options: c.options,
            ),
          ).config;
          final complaint = await checkConfig(engine, config);
          if (complaint.isNotEmpty) {
            failures.add('${c.name} on ${engine.value} rejected: $complaint');
            continue;
          }
          for (final server in [
            if (c.xrayServer != null) CoreEngine.xray,
            if (c.singboxServer != null) CoreEngine.singbox,
          ]) {
            String? problem;
            try {
              problem = await _carry(c, engine, server, profileFor, site);
            } on StateError catch (e) {
              problem = e.message;
            }
            results.add(
              '${c.name} | ${engine.value} | ${problem == null ? 'carried traffic' : 'FAILED'} (${server.value} server)',
            );
            if (problem != null) {
              failures.add(
                '=== ${c.name} on ${engine.value} -> ${server.value}: $problem',
              );
            }
          }
        }
      }
      expect(failures, isEmpty, reason: failures.join('\n\n'));
    });
  });
}
