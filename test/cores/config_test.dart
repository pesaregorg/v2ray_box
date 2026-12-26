@Timeout(Duration(minutes: 5))
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:v2ray_box/src/config/config_builder.dart';
import 'package:v2ray_box/src/config/connection_spec.dart';
import 'package:v2ray_box/v2ray_box.dart';

import 'cores.dart';
import 'fake_dns.dart';
import 'geo_dat.dart';
import 'keys.dart';

void main() {
  group('generated configurations', skip: coresMissing, () {
    late TestSite site;
    late Directory data;
    final running = <RunningCore>[];

    setUpAll(() async {
      site = await TestSite.start();
      data = await Directory.systemTemp.createTemp('v2ray_box_data');
      await writeGeoFiles(
        data.path,
        sites: {
          'category-ads-all': ['ads.test'],
          'category-ir': ['shop.test'],
        },
        ips: {
          'ir': ['5.22.0.0/16'],
        },
      );
    });
    tearDownAll(() async {
      await site.stop();
      await data.delete(recursive: true);
    });
    tearDown(() async {
      for (final core in running) {
        await core.stop();
      }
      running.clear();
    });

    Future<RunningCore> start(
      CoreEngine engine,
      String config,
      List<int> ports,
    ) async {
      final core = await RunningCore.start(engine, config, waitFor: ports);
      running.add(core);
      return core;
    }

    /// A VLESS server that answers for the test site; returns its port.
    Future<int> startServer() async {
      final port = await freePort();
      await start(
        CoreEngine.xray,
        xrayServer([
          {
            'listen': '127.0.0.1',
            'port': port,
            'protocol': 'vless',
            'settings': {
              'users': [
                {'id': uuid},
              ],
              'decryption': 'none',
            },
          },
        ], site),
        [port],
      );
      return port;
    }

    ProxyProfile vless(int port, {String host = '127.0.0.1'}) =>
        ProxyProfile.parse('vless://$uuid@$host:$port?encryption=none#n');

    Future<ConnectionSpec> spec(
      CoreEngine engine,
      List<ProxyProfile> profiles, {
      ConfigOptions options = const ConfigOptions(),
      OutboundGroupType group = OutboundGroupType.urlTest,
      String? rawConfig,
    }) async => ConnectionSpec(
      engine: engine,
      mode: VpnMode.proxy,
      platform: TargetPlatform.macOS,
      profiles: profiles,
      rawConfig: rawConfig,
      group: group,
      options: options.copyWith(logLevel: LogLevel.debug),
      socksPort: await freePort(),
      httpPort: await freePort(),
      statsPort: await freePort(),
      secret: 'secret',
      dataDirectory: data.path,
    );

    /// Runs the client and returns it with its HTTP proxy port.
    Future<(RunningCore, int, StartRequest)> connect(ConnectionSpec s) async {
      final request = buildStartRequest(s);
      final port = request.localProxy.anyHttpPort;
      return (await start(s.engine, request.config, [port]), port, request);
    }

    const everything = ConfigOptions(
      ipv6Mode: Ipv6Mode.preferIpv4,
      allowLan: true,
      proxyUsername: 'user',
      proxyPassword: 'secret',
      dns: DnsOptions(fakeDns: true, remote: 'tcp://8.8.8.8:53'),
      routing: RoutingOptions(
        directRegion: 'ir',
        blockAds: true,
        blockQuic: true,
        rules: [
          RoutingRule(
            target: RouteTarget.direct,
            domains: [
              'a.test',
              'full:b.test',
              'keyword:c',
              r'regexp:^d\.test$',
              'geosite:category-ir',
            ],
            ips: ['1.2.3.4', '10.1.0.0/16', 'private', 'geoip:ir'],
          ),
          RoutingRule(
            target: RouteTarget.proxy,
            ports: ['443', '1000-2000'],
            network: 'tcp',
          ),
          RoutingRule(target: RouteTarget.block, protocols: ['bittorrent']),
          RoutingRule(target: RouteTarget.proxy),
        ],
      ),
      mux: MuxOptions(enabled: true),
      fragment: FragmentOptions(enabled: true, noise: true),
    );

    for (final engine in CoreEngine.values) {
      test('${engine.value}: every platform, mode and option', () async {
        const tls =
            'vless://$uuid@node.test:443?security=tls&type=ws&path=%2F#n';
        final one = ProxyProfile.parse(tls);
        final chained = one.copyWith(
          detour: ProxyProfile.parse('socks://127.0.0.1:1080'),
        );
        final wireguard = ProxyProfile.parse(
          'wireguard://${base64Encode(List.filled(32, 1))}@node.test:51820'
          '?publickey=${base64Encode(List.filled(32, 2))}'
          '&address=10.0.0.2/32#wg',
        );
        final failures = <String>[];
        for (final platform in TargetPlatform.values) {
          for (final mode in VpnMode.values) {
            for (final (label, options) in [
              ('default', const ConfigOptions()),
              ('everything', everything),
              ('IPv6 only', const ConfigOptions(ipv6Mode: Ipv6Mode.only)),
              (
                'no sniffing',
                const ConfigOptions(sniffing: false, logLevel: LogLevel.none),
              ),
            ]) {
              for (final (kind, profiles, group) in [
                ('one', [one], OutboundGroupType.urlTest),
                ('chain', [chained], OutboundGroupType.urlTest),
                ('auto', [one, chained], OutboundGroupType.urlTest),
                (
                  'WireGuard in a group',
                  [wireguard, one],
                  OutboundGroupType.urlTest,
                ),
                (
                  'WireGuard as a hop',
                  [one.copyWith(detour: wireguard)],
                  OutboundGroupType.urlTest,
                ),
                if (engine == CoreEngine.xray)
                  ('balance', [one, wireguard], OutboundGroupType.loadBalance)
                else
                  ('selector', [one, wireguard], OutboundGroupType.selector),
              ]) {
                final request = buildStartRequest(
                  ConnectionSpec(
                    engine: engine,
                    mode: mode,
                    platform: platform,
                    profiles: profiles,
                    group: group,
                    options: options,
                    secret: 'secret',
                    dataDirectory: data.path,
                  ),
                );
                final what = '${platform.name} ${mode.name} $label $kind';
                final complaint = await checkConfig(engine, request.config);
                if (complaint.isNotEmpty) failures.add('$what: $complaint');
                if (request.bridgeConfig case final bridge?) {
                  final complaint = await checkConfig(CoreEngine.xray, bridge);
                  if (complaint.isNotEmpty) {
                    failures.add('$what bridge: $complaint');
                  }
                }
              }
            }
          }
        }
        expect(failures, isEmpty, reason: failures.take(5).join('\n\n'));
      });

      test('${engine.value}: server name goes to the direct DNS', () async {
        final dns = await FakeDns.start({'node.test': '127.0.0.1'});
        addTearDown(dns.stop);
        final (client, port, _) = await connect(
          await spec(engine, [
            vless(await startServer(), host: 'node.test'),
          ], options: ConfigOptions(dns: DnsOptions(direct: dns.address))),
        );
        expect(await fetchThrough(port), TestSite.body, reason: client.log);
        expect(dns.queries, contains('node.test'));
      });

      test('${engine.value}: chain passes through the detour', () async {
        final hopPort = await freePort();
        final hop = await start(
          CoreEngine.singbox,
          jsonEncode({
            'log': {'level': 'debug'},
            'inbounds': [
              {'type': 'socks', 'listen': '127.0.0.1', 'listen_port': hopPort},
            ],
          }),
          [hopPort],
        );
        final serverPort = await startServer();
        final (client, port, _) = await connect(
          await spec(engine, [
            vless(serverPort).copyWith(
              detour: ProxyProfile.parse('socks://127.0.0.1:$hopPort'),
            ),
          ]),
        );
        expect(await fetchThrough(port), TestSite.body, reason: client.log);
        expect(hop.log, contains('127.0.0.1:$serverPort'));
      });

      test('${engine.value}: auto-select avoids a dead server', () async {
        final (client, port, _) = await connect(
          await spec(
            engine,
            [vless(await freePort()), vless(await startServer())],
            options: const ConfigOptions(
              connectionTestUrl: 'http://${TestSite.host}/',
            ),
          ),
        );
        var body = '';
        for (var i = 0; i < 20 && body != TestSite.body; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 500));
          body = await fetchThrough(port);
        }
        expect(body, TestSite.body, reason: client.log);
      });

      test('${engine.value}: local ports ask for the password', () async {
        final (client, port, _) = await connect(
          await spec(
            engine,
            [vless(await startServer())],
            options: const ConfigOptions(
              proxyUsername: 'user',
              proxyPassword: 'secret',
            ),
          ),
        );
        expect(await fetchThrough(port), isNot(TestSite.body));
        expect(
          await fetchThrough(port, credentials: 'user:secret'),
          TestSite.body,
          reason: client.log,
        );
      });

      test('${engine.value}: rules send traffic direct or block it', () async {
        final dns = await FakeDns.start({'shop.test': '127.0.0.1'});
        addTearDown(dns.stop);
        // geosite only exists offline for Xray; sing-box downloads rule sets.
        final geo = engine == CoreEngine.xray;
        final (client, port, _) = await connect(
          await spec(
            engine,
            [vless(await startServer())],
            options: ConfigOptions(
              dns: DnsOptions(direct: dns.address),
              routing: RoutingOptions(
                directRegion: geo ? 'ir' : null,
                blockAds: geo,
                rules: [
                  if (!geo) ...const [
                    RoutingRule(
                      target: RouteTarget.block,
                      domains: ['ads.test'],
                    ),
                    RoutingRule(
                      target: RouteTarget.direct,
                      domains: ['shop.test'],
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
        expect(await fetchThrough(port), TestSite.body, reason: client.log);
        expect(
          await fetchThrough(port, host: 'www.ads.test'),
          isNot(TestSite.body),
        );
        // A name that only ends in the same letters is a different domain.
        expect(
          await fetchThrough(port, host: 'notshop.test'),
          TestSite.body,
          reason: client.log,
        );
        // The server ignores the port, a direct connection does not: nothing
        // listens on 80, so only the site's own port answers directly.
        expect(
          await fetchThrough(port, host: 'shop.test'),
          isNot(TestSite.body),
        );
        expect(
          await fetchThrough(port, host: 'shop.test:${site.port}'),
          TestSite.body,
          reason: client.log,
        );
      });

      test('${engine.value}: raw config gets a port and stats', () async {
        final serverPort = await startServer();
        final raw = engine == CoreEngine.xray
            ? {
                'outbounds': [
                  {
                    'protocol': 'vless',
                    'settings': {
                      'address': '127.0.0.1',
                      'port': serverPort,
                      'id': uuid,
                      'encryption': 'none',
                    },
                  },
                ],
              }
            : {
                'outbounds': [
                  {
                    'type': 'vless',
                    'server': '127.0.0.1',
                    'server_port': serverPort,
                    'uuid': uuid,
                  },
                ],
              };
        final (client, port, request) = await connect(
          await spec(engine, const [], rawConfig: jsonEncode(raw)),
        );
        expect(await fetchThrough(port), TestSite.body, reason: client.log);
        expect(await _downloaded(request.stats!), greaterThan(0));
      });

      test('${engine.value}: stats endpoint counts the traffic', () async {
        final (client, port, request) = await connect(
          await spec(engine, [vless(await startServer())]),
        );
        expect(await fetchThrough(port), TestSite.body, reason: client.log);
        expect(await _downloaded(request.stats!), greaterThan(0));
      });
    }

    test('singbox and xray: tunnel DNS is answered by the remote server, '
        'through the proxy', () async {
      final remote = await FakeDns.start({'real.test': '203.0.113.9'});
      addTearDown(remote.stop);
      final serverPort = await freePort();
      final server = await start(
        CoreEngine.singbox,
        jsonEncode({
          'log': {'level': 'debug'},
          'inbounds': [
            {
              'type': 'vless',
              'listen': '127.0.0.1',
              'listen_port': serverPort,
              'users': [
                {'uuid': uuid},
              ],
            },
          ],
        }),
        [serverPort],
      );
      for (final engine in CoreEngine.values) {
        final base = await spec(engine, [
          vless(serverPort),
        ], options: ConfigOptions(dns: DnsOptions(remote: remote.address)));
        final request = buildStartRequest(
          ConnectionSpec.fromJson({...base.toJson(), 'mode': 'vpn'}),
        );
        final config = jsonDecode(request.config) as Map<String, dynamic>;
        final dnsPort = await freePort();
        (config['inbounds'] as List)[0] = engine == CoreEngine.xray
            ? {
                'tag': 'tun-in',
                'listen': '127.0.0.1',
                'port': dnsPort,
                'protocol': 'tunnel',
                'settings': {
                  'address': '1.1.1.1',
                  'port': 53,
                  'network': 'udp',
                },
              }
            : {
                'type': 'direct',
                'tag': 'tun-in',
                'listen': '127.0.0.1',
                'listen_port': dnsPort,
                'network': 'udp',
                'override_address': '1.1.1.1',
                'override_port': 53,
              };
        final client = await start(engine, jsonEncode(config), [
          request.localProxy.anyHttpPort,
        ]);
        final before = remote.queries.length;
        expect(
          await askDns(dnsPort, 'real.test'),
          '203.0.113.9',
          reason: client.log,
        );
        expect(remote.queries.length, greaterThan(before));
      }
      expect(server.log, contains(remote.address));
    });

    test('xray: load balancing uses every server', () async {
      final (client, port, request) = await connect(
        await spec(CoreEngine.xray, [
          vless(await startServer()),
          vless(await startServer()),
        ], group: OutboundGroupType.loadBalance),
      );
      for (var i = 0; i < 4; i++) {
        expect(await fetchThrough(port), TestSite.body, reason: client.log);
      }
      for (final tag in request.stats!.outboundTags) {
        final spec = StatsSpec(
          type: request.stats!.type,
          address: request.stats!.address,
          outboundTags: [tag],
        );
        expect(await _downloaded(spec), greaterThan(0), reason: tag);
      }
    });

    test('Android bridge carries TCP and DNS into sing-box', () async {
      final base = await spec(
        CoreEngine.singbox,
        [vless(await startServer())],
        options: const ConfigOptions(
          dns: DnsOptions(fakeDns: true),
          proxyUsername: 'user',
          proxyPassword: 'secret',
        ),
      );
      final request = buildStartRequest(
        ConnectionSpec.fromJson({
          ...base.toJson(),
          'platform': 'android',
          'mode': 'vpn',
        }),
      );
      final client = await start(CoreEngine.singbox, request.config, [
        base.socksPort,
      ]);

      // The device cannot exist here, so fixed-destination ports stand in for
      // the packets an app would send.
      final dnsPort = await freePort();
      Map<String, dynamic> bridgeTo(String address, int target, int port) {
        final bridge = jsonDecode(request.bridgeConfig!) as Map<String, dynamic>
          ..['inbounds'] = [
            {
              'listen': '127.0.0.1',
              'port': port,
              'protocol': 'tunnel',
              'settings': {
                'address': address,
                'port': target,
                'network': 'tcp,udp',
              },
            },
          ];
        return bridge;
      }

      await start(
        CoreEngine.xray,
        jsonEncode(bridgeTo('1.1.1.1', 53, dnsPort)),
        [dnsPort],
      );
      final fake = await askDns(dnsPort, TestSite.host);
      expect(fake, startsWith('198.18.'), reason: client.log);

      final webPort = await freePort();
      await start(CoreEngine.xray, jsonEncode(bridgeTo(fake!, 80, webPort)), [
        webPort,
      ]);
      final response = await (await HttpClient().getUrl(
        Uri.parse('http://127.0.0.1:$webPort/'),
      )).close();
      expect(
        await response.transform(utf8.decoder).join(),
        TestSite.body,
        reason: client.log,
      );
    });

    test('xray: DNS arriving on the tunnel gets fake addresses that '
        'lead back to the name', () async {
      final base = await spec(CoreEngine.xray, [
        vless(await startServer()),
      ], options: const ConfigOptions(dns: DnsOptions(fakeDns: true)));
      final config =
          jsonDecode(
                buildStartRequest(
                  ConnectionSpec.fromJson({...base.toJson(), 'mode': 'vpn'}),
                ).config,
              )
              as Map<String, dynamic>;
      // Creating the device needs root, so two ports with the tunnel's
      // sniffing settings stand in for it: one for DNS, one for HTTP.
      final inbounds = config['inbounds'] as List;
      final sniffing = (inbounds.first as Map)['sniffing'];
      final (dnsPort, webPort) = (await freePort(), await freePort());
      inbounds
        ..removeAt(0)
        ..addAll([
          {
            'tag': 'tun-in',
            'listen': '127.0.0.1',
            'port': dnsPort,
            'protocol': 'tunnel',
            'settings': {'address': '1.1.1.1', 'port': 53, 'network': 'udp'},
          },
          {
            'tag': 'web',
            'listen': '127.0.0.1',
            'port': webPort,
            'protocol': 'http',
            'sniffing': sniffing,
          },
        ]);
      final client = await start(CoreEngine.xray, jsonEncode(config), [
        webPort,
      ]);
      final fake = await askDns(dnsPort, TestSite.host);
      expect(fake, startsWith('198.'), reason: client.log);
      expect(await fetchThrough(webPort, host: fake!), TestSite.body);
      expect(client.log, contains(TestSite.host));
    });

    test('Shadowsocks over ShadowTLS', () async {
      final keys = await TestKeys.create();
      addTearDown(keys.dispose);
      final port = await freePort();
      await start(
        CoreEngine.singbox,
        singboxServer([
          {
            'type': 'shadowtls',
            'listen': '127.0.0.1',
            'listen_port': port,
            'version': 3,
            'users': [
              {'password': 'tls-secret'},
            ],
            'handshake': {
              'server': '127.0.0.1',
              'server_port': keys.realityTarget.port,
            },
            'detour': 'ss-in',
          },
          {
            'type': 'shadowsocks',
            'tag': 'ss-in',
            'listen': '127.0.0.1',
            'method': 'aes-256-gcm',
            'password': 'secret',
          },
        ], site),
        [port],
      );
      final profile = ProxyProfile.parse(
        'ss://aes-256-gcm:secret@127.0.0.1:$port?plugin=shadow-tls%3B'
        'host%3D$serverName%3Bpassword%3Dtls-secret%3Bversion%3D3#n',
      );
      expect(profile.supports(CoreEngine.xray), isFalse);
      final request = buildStartRequest(
        await spec(CoreEngine.singbox, [profile]),
      );
      // Links have no way to accept the test certificate.
      final config = request.config.replaceFirst(
        '"server_name":"$serverName"',
        '"insecure":true,"server_name":"$serverName"',
      );
      final local = request.localProxy.mixedPort;
      final client = await start(CoreEngine.singbox, config, [local]);
      expect(await fetchThrough(local), TestSite.body, reason: client.log);
    });
  });
}

/// Downloaded bytes according to the endpoint the platforms poll.
Future<int> _downloaded(StatsSpec stats) async {
  final clash = stats.type == StatsSpec.typeClash;
  final client = HttpClient();
  final request = await client.getUrl(
    Uri.parse(
      'http://${stats.address}/${clash ? 'connections' : 'debug/vars'}',
    ),
  );
  if (clash) request.headers.set('Authorization', 'Bearer ${stats.secret}');
  final body = await (await request.close()).transform(utf8.decoder).join();
  client.close();
  final json = jsonDecode(body) as Map<String, dynamic>;
  if (clash) return json['downloadTotal'] as int;
  final outbounds = (json['stats'] as Map)['outbound'] as Map;
  return stats.outboundTags
      .map((tag) => (outbounds[tag] as Map?)?['downlink'] as int? ?? 0)
      .fold<int>(0, (a, b) => a + b);
}
