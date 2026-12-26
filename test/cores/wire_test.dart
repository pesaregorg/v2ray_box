@Timeout(Duration(minutes: 2))
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:v2ray_box/src/config/config_builder.dart';
import 'package:v2ray_box/src/config/connection_spec.dart';
import 'package:v2ray_box/v2ray_box.dart';

import 'cores.dart';
import 'keys.dart' show uuid;

/// Options that only change how bytes travel. A core that ignored them would
/// still carry traffic, so these tests look at the bytes themselves.
void main() {
  group('on the wire', skip: coresMissing, () {
    final running = <RunningCore>[];
    tearDown(() async {
      for (final core in running) {
        await core.stop();
      }
      running.clear();
    });

    Future<int> startClient(
      CoreEngine engine,
      String link,
      ConfigOptions options,
    ) async {
      final request = buildStartRequest(
        ConnectionSpec(
          engine: engine,
          mode: VpnMode.proxy,
          platform: TargetPlatform.macOS,
          profiles: [ProxyProfile.parse(link)],
          options: options,
          socksPort: await freePort(),
          httpPort: await freePort(),
          statsPort: await freePort(),
        ),
      );
      final port = request.localProxy.anyHttpPort;
      running.add(
        await RunningCore.start(engine, request.config, waitFor: [port]),
      );
      return port;
    }

    /// Sizes of the first pieces a TLS server receives from the client.
    Future<List<int>> helloPieces(
      CoreEngine engine,
      String query,
      ConfigOptions options,
    ) async {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final pieces = <int>[];
      server.listen((socket) {
        final mine = pieces.isEmpty;
        socket.listen((data) {
          if (mine) pieces.add(data.length);
        }, onError: (_) {});
      });
      final port = await startClient(
        engine,
        'vless://$uuid@127.0.0.1:${server.port}?$query',
        options,
      );
      unawaited(fetchThrough(port));
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      await server.close();
      return pieces;
    }

    const fragment = ConfigOptions(fragment: FragmentOptions(enabled: true));
    for (final engine in CoreEngine.values) {
      for (final query in [
        'security=tls&sni=a.example.com&fp=chrome',
        // sing-box has no fragment for REALITY.
        if (engine == CoreEngine.xray)
          'security=reality&sni=a.example.com'
              '&pbk=jNXHt1yRo0vDuchQlIP6Z0ZvjT3KtzVI-T4E7RoLJS0',
      ]) {
        final kind = query.split('&').first;
        test(
          '${engine.value}: fragment splits the ClientHello, $kind',
          () async {
            final whole = await helloPieces(
              engine,
              query,
              const ConfigOptions(),
            );
            final split = await helloPieces(engine, query, fragment);
            expect(split.first, lessThan(whole.first), reason: '$whole $split');
            expect(split.length, greaterThan(whole.length));
          },
        );
      }

      test('${engine.value}: mux shares one connection', () async {
        final site = await TestSite.start();
        addTearDown(site.stop);
        final serverPort = await freePort();
        running.add(
          await RunningCore.start(
            engine,
            engine == CoreEngine.xray
                ? xrayServer([
                    {
                      'listen': '127.0.0.1',
                      'port': serverPort,
                      'protocol': 'vless',
                      'settings': {
                        'users': [
                          {'id': uuid},
                        ],
                        'decryption': 'none',
                      },
                    },
                  ], site)
                : singboxServer([
                    {
                      'type': 'vless',
                      'listen': '127.0.0.1',
                      'listen_port': serverPort,
                      'users': [
                        {'uuid': uuid},
                      ],
                      'multiplex': {'enabled': true},
                    },
                  ], site),
            waitFor: [serverPort],
          ),
        );

        Future<int> connections(ConfigOptions options) async {
          var count = 0;
          final relay = await ServerSocket.bind(
            InternetAddress.loopbackIPv4,
            0,
          );
          relay.listen((from) async {
            count++;
            final to = await Socket.connect('127.0.0.1', serverPort);
            unawaited(from.cast<List<int>>().pipe(to).catchError((_) {}));
            unawaited(to.cast<List<int>>().pipe(from).catchError((_) {}));
          });
          final port = await startClient(
            engine,
            'vless://$uuid@127.0.0.1:${relay.port}?encryption=none',
            options,
          );
          for (var i = 0; i < 4; i++) {
            expect(await fetchThrough(port), TestSite.body);
          }
          await relay.close();
          return count;
        }

        expect(await connections(const ConfigOptions()), 4);
        expect(
          await connections(
            const ConfigOptions(mux: MuxOptions(enabled: true)),
          ),
          lessThan(4),
        );
      });
    }

    test('xray: noise goes out before the first real packet', () async {
      Future<int> firstPacket(ConfigOptions options) async {
        final server = await RawDatagramSocket.bind(
          InternetAddress.loopbackIPv4,
          0,
        );
        final size = Completer<int>();
        server.listen((event) {
          final packet = event == RawSocketEvent.read ? server.receive() : null;
          if (packet != null && !size.isCompleted) {
            size.complete(packet.data.length);
          }
        });
        final port = await startClient(
          CoreEngine.xray,
          'hy2://p@127.0.0.1:${server.port}?sni=a.example.com',
          options,
        );
        unawaited(fetchThrough(port));
        final result = await size.future.timeout(const Duration(seconds: 5));
        server.close();
        return result;
      }

      expect(await firstPacket(const ConfigOptions()), greaterThan(1000));
      expect(
        await firstPacket(
          const ConfigOptions(fragment: FragmentOptions(noise: true)),
        ),
        inInclusiveRange(10, 20),
      );
    });
  });
}
