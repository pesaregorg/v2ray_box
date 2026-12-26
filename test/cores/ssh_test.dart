library;

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:v2ray_box/src/config/config_builder.dart';
import 'package:v2ray_box/src/config/connection_spec.dart';
import 'package:v2ray_box/v2ray_box.dart';

import 'cores.dart';

/// No core has an SSH server, so this uses the system's `sshd` as the current
/// user, with throw-away keys.
void main() {
  const sshd = '/usr/sbin/sshd';
  final missing = File(sshd).existsSync() ? coresMissing : 'no $sshd';

  test('SSH with a private key and a host key', skip: missing, () async {
    final dir = await Directory.systemTemp.createTemp('v2ray_box_ssh');
    addTearDown(() => dir.delete(recursive: true));
    for (final name in ['host', 'user']) {
      await Process.run('ssh-keygen', [
        ...['-q', '-t', 'ed25519', '-N', '', '-f', '${dir.path}/$name'],
      ]);
    }
    final port = await freePort();
    await File('${dir.path}/config').writeAsString('''
ListenAddress 127.0.0.1
Port $port
HostKey ${dir.path}/host
AuthorizedKeysFile ${dir.path}/user.pub
StrictModes no
UsePAM no
PidFile none
LogLevel VERBOSE
''');
    final log = StringBuffer();
    final server = await Process.start(sshd, [
      ...['-D', '-e', '-f', '${dir.path}/config'],
    ]);
    addTearDown(server.kill);
    server.stderr.listen((data) => log.write(String.fromCharCodes(data)));
    await Future<void>.delayed(const Duration(milliseconds: 500));

    final site = await TestSite.start();
    addTearDown(site.stop);
    final hostKey = (await File(
      '${dir.path}/host.pub',
    ).readAsString()).split(' ').take(2).join(' ');
    final userKey = await File('${dir.path}/user').readAsString();
    final link =
        'ssh://${Platform.environment['USER']}@127.0.0.1:$port'
        '?pk=${Uri.encodeComponent(userKey)}'
        '&hk=${Uri.encodeComponent(hostKey)}#ssh';
    Future<String> fetch(String link) async {
      final request = buildStartRequest(
        ConnectionSpec(
          engine: CoreEngine.singbox,
          mode: VpnMode.proxy,
          platform: TargetPlatform.macOS,
          profiles: [ProxyProfile.parse(link)],
          // The target is on loopback, which would otherwise go directly.
          options: const ConfigOptions(
            routing: RoutingOptions(bypassLan: false),
          ),
          socksPort: await freePort(),
          statsPort: await freePort(),
        ),
      );
      expect(await checkConfig(CoreEngine.singbox, request.config), '');
      final local = request.localProxy.mixedPort;
      final client = await RunningCore.start(
        CoreEngine.singbox,
        request.config,
        waitFor: [local],
      );
      final body = await fetchThrough(local, host: '127.0.0.1:${site.port}');
      await client.stop();
      return body;
    }

    expect(await fetch(link), TestSite.body, reason: '$log');
    expect('$log', contains('Accepted publickey'));
    // Another host key must not be accepted.
    final wrong = (await File(
      '${dir.path}/user.pub',
    ).readAsString()).split(' ').take(2).join(' ');
    expect(
      await fetch(
        '${link.split('&hk=').first}&hk=${Uri.encodeComponent(wrong)}',
      ),
      isNot(TestSite.body),
    );
  });
}
