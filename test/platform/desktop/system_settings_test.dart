import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:v2ray_box/src/platform/desktop/core_process.dart';
import 'package:v2ray_box/src/platform/desktop/shell.dart';
import 'package:v2ray_box/src/platform/desktop/system_settings.dart';

/// Answers commands from [answers], by their words joined with spaces.
CommandRunner fake(Map<String, String> answers) => (command) async {
  final answer = answers[command.join(' ')];
  return ProcessResult(0, answer == null ? 1 : 0, answer ?? '', '');
};

Iterable<String> lines(List<Command> commands) =>
    commands.map((command) => command.join(' '));

void main() {
  group('macOS', () {
    String proxy(String enabled, String server, int port) =>
        'Enabled: $enabled\nServer: $server\nPort: $port\n'
        'Authenticated Proxy Enabled: 0\n';
    final run = fake({
      'networksetup -listnetworkserviceorder':
          'An asterisk (*) denotes that a network service is disabled.\n'
          '(1) USB (LAN) 2\n(Hardware Port: USB, Device: en9)\n\n'
          '(*) Off\n(Hardware Port: Wi-Fi, Device: en0)\n\n'
          '(3) Some VPN\n(Hardware Port: com.example.vpn, Device: )\n\n',
      'networksetup -getwebproxy USB (LAN) 2': proxy('Yes', '10.1.1.1', 3128),
      'networksetup -getsecurewebproxy USB (LAN) 2': proxy('No', '', 0),
      'networksetup -getsocksfirewallproxy USB (LAN) 2': proxy('No', '', 0),
      'networksetup -getautoproxyurl USB (LAN) 2':
          'URL: http://wpad/x.pac\nEnabled: Yes\n',
      'networksetup -getproxyautodiscovery USB (LAN) 2':
          'Auto Proxy Discovery: Off\n',
      'networksetup -getproxybypassdomains USB (LAN) 2': '*.corp\n10/8\n',
      'networksetup -getdnsservers USB (LAN) 2':
          "There aren't any DNS Servers set on USB (LAN) 2.\n",
    });

    test('proxy, for services with a device only', () async {
      final change = await macProxyChange(run, httpPort: 81, socksPort: 80);
      expect(lines(change.apply), [
        'networksetup -setwebproxy USB (LAN) 2 127.0.0.1 81',
        'networksetup -setsecurewebproxy USB (LAN) 2 127.0.0.1 81',
        'networksetup -setsocksfirewallproxy USB (LAN) 2 127.0.0.1 80',
        'networksetup -setautoproxystate USB (LAN) 2 off',
        'networksetup -setproxybypassdomains USB (LAN) 2 localhost 127.0.0.1 '
            '*.local 169.254/16',
      ]);
      expect(lines(change.restore), [
        'networksetup -setwebproxy USB (LAN) 2 10.1.1.1 3128',
        'networksetup -setwebproxystate USB (LAN) 2 on',
        'networksetup -setsecurewebproxy USB (LAN) 2  0',
        'networksetup -setsecurewebproxystate USB (LAN) 2 off',
        'networksetup -setsocksfirewallproxy USB (LAN) 2  0',
        'networksetup -setsocksfirewallproxystate USB (LAN) 2 off',
        'networksetup -setautoproxystate USB (LAN) 2 on',
        'networksetup -setproxybypassdomains USB (LAN) 2 *.corp 10/8',
      ]);
    });

    test('only a SOCKS port', () async {
      final change = await macProxyChange(run, httpPort: 0, socksPort: 80);
      expect(
        lines(change.apply),
        containsAll([
          'networksetup -setwebproxystate USB (LAN) 2 off',
          'networksetup -setsocksfirewallproxy USB (LAN) 2 127.0.0.1 80',
        ]),
      );
    });

    test('DNS', () async {
      final change = await macDnsChange(run, ['1.1.1.1', '1.0.0.1']);
      expect(lines(change.apply), [
        'networksetup -setdnsservers USB (LAN) 2 1.1.1.1 1.0.0.1',
      ]);
      expect(lines(change.restore), [
        'networksetup -setdnsservers USB (LAN) 2 Empty',
      ]);
    });
  });

  group('Windows', () {
    const key =
        r'HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings';

    Future<SettingsChange> change(String values, {int httpPort = 81}) =>
        windowsProxyChange(
          fake({'reg query $key': '\r\nHKEY_CURRENT_USER\\...\r\n$values'}),
          httpPort: httpPort,
          socksPort: 80,
        );

    test('nothing was set', () async {
      final c = await change('    ProxyEnable    REG_DWORD    0x0\r\n');
      expect(lines(c.apply), [
        'reg add $key /v ProxyServer /t REG_SZ /d 127.0.0.1:81 /f',
        'reg add $key /v ProxyOverride /t REG_SZ '
            '/d localhost;127.*;<local> /f',
        'reg add $key /v ProxyEnable /t REG_DWORD /d 1 /f',
      ]);
      expect(lines(c.restore), [
        'reg delete $key /v ProxyServer /f',
        'reg delete $key /v ProxyOverride /f',
        'reg add $key /v ProxyEnable /t REG_DWORD /d 0x0 /f',
      ]);
    });

    test('a proxy and a script were set', () async {
      final c = await change(
        '    ProxyEnable    REG_DWORD    0x1\r\n'
        '    ProxyServer    REG_SZ    corp proxy:8080\r\n'
        '    ProxyOverride    REG_SZ    <local>\r\n'
        '    AutoConfigURL    REG_SZ    http://wpad/x.pac\r\n'
        '    User Agent    REG_SZ    Mozilla/4.0\r\n',
      );
      expect(lines(c.apply).last, 'reg delete $key /v AutoConfigURL /f');
      expect(lines(c.restore), [
        'reg add $key /v ProxyServer /t REG_SZ /d corp proxy:8080 /f',
        'reg add $key /v ProxyOverride /t REG_SZ /d <local> /f',
        'reg add $key /v ProxyEnable /t REG_DWORD /d 0x1 /f',
        'reg add $key /v AutoConfigURL /t REG_SZ /d http://wpad/x.pac /f',
      ]);
    });

    test('only a SOCKS port', () async {
      final c = await change('', httpPort: 0);
      expect(lines(c.apply).first, contains('/d socks=127.0.0.1:80 /f'));
    });

    test('PowerShell gets the script unchanged', () {
      const script = "Write-Output 'نام'";
      final bytes = base64Decode(powerShell(script).last);
      expect(
        String.fromCharCodes([
          for (var i = 0; i < bytes.length; i += 2)
            bytes[i] | bytes[i + 1] << 8,
        ]),
        script,
      );
      expect(psLine(["it's", r'$x "y"']), r"""& 'it''s' '$x "y"'""");
    });

    test('elevated script', () {
      final script = windowsElevatedScript(
        [r"C:\it's\xray.exe", 'run', '-c', r'C:\a b\config.json'],
        files: ElevatedFiles(r'C:\a b'),
        appPid: 42,
      );
      expect(
        script,
        allOf(
          contains(r"-FilePath 'C:\it''s\xray.exe'"),
          contains(
            """-ArgumentList '"run"','"-c"','"C:\\a b\\config.json"' """,
          ),
          contains(r"(Test-Path 'C:\a b/alive')"),
          contains('Get-Process -Id 42 '),
        ),
      );
    });
  });

  group('Linux', () {
    test('no desktop settings', () async {
      Future<ProcessResult> none(Command command) async =>
          throw ProcessException(command.first, []);
      expect(await gnomeProxyChange(none, httpPort: 1, socksPort: 1), isNull);
      expect(await kdeProxyChange(none, httpPort: 1, socksPort: 1), isNull);
      // gsettings is there, but GNOME's schemas are not.
      expect(
        await gnomeProxyChange(fake({}), httpPort: 1, socksPort: 1),
        isNull,
      );
    });

    final real = Platform.environment['V2RAY_BOX_PROXY_TEST'] == '1';
    for (final (name, make, read) in [
      (
        'GNOME',
        gnomeProxyChange,
        ['gsettings', 'list-recursively', 'org.gnome.system.proxy'],
      ),
      ('KDE', kdeProxyChange, ['sh', '-c', r'cat "$HOME/.config/kioslaverc"']),
    ]) {
      test('$name, with its own tools', () async {
        // KDE's tool writes the lines in another order.
        Future<String> settings() async => (const LineSplitter().convert(
          '${(await runCommand(read)).stdout}',
        )..sort()).join('\n');
        final temp = await Directory.systemTemp.createTemp();
        final before = await settings();
        final change = (await make(runCommand, httpPort: 81, socksPort: 80))!;
        final applied = await AppliedSettings.apply(
          change,
          record: '${temp.path}/record',
        );
        final during = await settings();
        printOnFailure('$before\n---\n$during');
        expect(during, allOf(contains('81'), contains('80')));
        await applied.restore();
        expect(await settings(), before);
        await temp.delete(recursive: true);
      }, skip: real ? false : 'set V2RAY_BOX_PROXY_TEST=1 in a container');
    }
  });
}
