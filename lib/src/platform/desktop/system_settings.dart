import 'dart:convert';
import 'dart:io';

import 'shell.dart';
import 'win32.dart';

/// A change to the operating system's settings, with the way back.
class SettingsChange {
  /// Commands that make the change, and commands that undo it.
  const SettingsChange(this.apply, this.restore);

  /// Makes the change. The first failure counts.
  final List<Command> apply;

  /// Puts the previous values back. Each command runs whether or not the ones
  /// before it worked.
  final List<Command> restore;
}

// --------------------------------------------------------------------- macOS

/// Network services with a device: Wi-Fi, Ethernet and so on, but neither
/// disabled ones nor those of VPN apps.
Future<List<String>> _macServices(CommandRunner run) async {
  final result = await run(['networksetup', '-listnetworkserviceorder']);
  return [
    // (1) Wi-Fi
    // (Hardware Port: Wi-Fi, Device: en0)
    for (final match in RegExp(
      r'^\(\d+\) (.+)\n\(Hardware Port: .*, Device: (\S+)\)$',
      multiLine: true,
    ).allMatches('${result.stdout}'))
      match[1]!,
  ];
}

Future<String> _networksetup(
  CommandRunner run,
  String option,
  String service,
) async => '${(await run(['networksetup', option, service])).stdout}'.trim();

/// Points every network service at the local ports, so that the proxy stays
/// in use when the Mac moves from Wi-Fi to a cable.
///
/// ponytail: a previous proxy with a password comes back without it, because
/// `networksetup` does not show passwords.
Future<SettingsChange> macProxyChange(
  CommandRunner run, {
  required int httpPort,
  required int socksPort,
}) async {
  final apply = <Command>[];
  final restore = <Command>[];
  void both(Command change, Command back) {
    apply.add(['networksetup', ...change]);
    restore.add(['networksetup', ...back]);
  }

  for (final service in await _macServices(run)) {
    for (final (kind, port) in [
      ('webproxy', httpPort),
      ('securewebproxy', httpPort),
      ('socksfirewallproxy', socksPort),
    ]) {
      final before = _fields(await _networksetup(run, '-get$kind', service));
      restore.addAll([
        [
          'networksetup',
          '-set$kind',
          service,
          before['Server'] ?? '',
          before['Port'] ?? '0',
        ],
        // Setting an address also turns the proxy on, so this comes last.
        [
          'networksetup',
          '-set${kind}state',
          service,
          before['Enabled'] == 'Yes' ? 'on' : 'off',
        ],
      ]);
      apply.add(
        port == 0
            ? ['networksetup', '-set${kind}state', service, 'off']
            : ['networksetup', '-set$kind', service, '127.0.0.1', '$port'],
      );
    }
    // Automatic configuration would win over the addresses above.
    final auto = _fields(await _networksetup(run, '-getautoproxyurl', service));
    if (auto['Enabled'] == 'Yes') {
      both(
        ['-setautoproxystate', service, 'off'],
        ['-setautoproxystate', service, 'on'],
      );
    }
    final discovery = _fields(
      await _networksetup(run, '-getproxyautodiscovery', service),
    );
    if (discovery['Auto Proxy Discovery'] == 'On') {
      both(
        ['-setproxyautodiscovery', service, 'off'],
        ['-setproxyautodiscovery', service, 'on'],
      );
    }
    both(
      [
        '-setproxybypassdomains',
        service,
        'localhost',
        '127.0.0.1',
        '*.local',
        '169.254/16',
      ],
      [
        '-setproxybypassdomains',
        service,
        ..._listOrEmpty(
          await _networksetup(run, '-getproxybypassdomains', service),
        ),
      ],
    );
  }
  return SettingsChange(apply, restore);
}

/// Points every network service at [servers]. Without this, lookups to a
/// resolver on the LAN never enter the tunnel: the LAN has a more specific
/// route, and on macOS neither core changes the system's resolver.
Future<SettingsChange> macDnsChange(
  CommandRunner run,
  List<String> servers,
) async {
  final services = await _macServices(run);
  return SettingsChange(
    [
      for (final service in services)
        ['networksetup', '-setdnsservers', service, ...servers],
    ],
    [
      for (final service in services)
        [
          'networksetup',
          '-setdnsservers',
          service,
          ..._listOrEmpty(await _networksetup(run, '-getdnsservers', service)),
        ],
    ],
  );
}

/// `Name: value` lines.
Map<String, String> _fields(String text) => {
  for (final line in const LineSplitter().convert(text))
    if (line.contains(':'))
      line.substring(0, line.indexOf(':')).trim(): line
          .substring(line.indexOf(':') + 1)
          .trim(),
};

/// One entry per line, or `networksetup`'s word for none. An empty list is
/// printed as a sentence ("There aren't any ..."); an empty line is a list
/// with an empty entry, which System Settings can leave behind.
List<String> _listOrEmpty(String text) =>
    text.contains(' ') ? ['Empty'] : text.split('\n');

// --------------------------------------------------------------------- Linux

const _gnome = 'org.gnome.system.proxy';

/// GNOME's proxy settings, which many other desktops and browsers follow too.
/// Null when they do not exist here.
Future<SettingsChange?> gnomeProxyChange(
  CommandRunner run, {
  required int httpPort,
  required int socksPort,
}) async {
  // `mode` comes last: it is what turns the rest on, and off again.
  final wanted = {
    for (final (kind, port) in [
      ('http', httpPort),
      ('https', httpPort),
      ('socks', socksPort),
    ]) ...{
      ('$_gnome.$kind', 'host'): port == 0 ? "''" : "'127.0.0.1'",
      ('$_gnome.$kind', 'port'): '$port',
    },
    (_gnome, 'mode'): "'manual'",
  };
  final restore = <Command>[];
  for (final (schema, key) in wanted.keys) {
    final ProcessResult before;
    try {
      before = await run(['gsettings', 'get', schema, key]);
    } on ProcessException {
      return null;
    }
    if (before.exitCode != 0) return null;
    restore.add(['gsettings', 'set', schema, key, '${before.stdout}'.trim()]);
  }
  return SettingsChange([
    for (final MapEntry(key: (schema, key), :value) in wanted.entries)
      ['gsettings', 'set', schema, key, value],
  ], restore);
}

/// KDE's proxy settings. Null when its tools are not installed.
Future<SettingsChange?> kdeProxyChange(
  CommandRunner run, {
  required int httpPort,
  required int socksPort,
}) async {
  Command key(String tool, String name) => [
    tool,
    '--file',
    'kioslaverc',
    '--group',
    'Proxy Settings',
    '--key',
    name,
  ];
  // Running KDE programs read the file again on this signal.
  const reload = [
    'dbus-send',
    '--type=signal',
    '/KIO/Scheduler',
    'org.kde.KIO.Scheduler.reparseSlaveConfiguration',
    'string:',
  ];
  final http = httpPort == 0 ? '' : 'http://127.0.0.1:$httpPort';
  final wanted = {
    'httpProxy': http,
    'httpsProxy': http,
    'socksProxy': socksPort == 0 ? '' : 'socks://127.0.0.1:$socksPort',
    'ProxyType': '1',
  };
  for (final version in ['6', '5']) {
    final restore = <Command>[];
    try {
      for (final name in wanted.keys) {
        final before = await run(key('kreadconfig$version', name));
        final value = '${before.stdout}'.trim();
        restore.add([
          ...key('kwriteconfig$version', name),
          if (value.isEmpty) '--delete' else value,
        ]);
      }
    } on ProcessException {
      continue;
    }
    return SettingsChange(
      [
        for (final MapEntry(key: name, :value) in wanted.entries)
          [...key('kwriteconfig$version', name), value],
        reload,
      ],
      [...restore, reload],
    );
  }
  return null;
}

// ------------------------------------------------------------------- Windows

const _internetSettings =
    r'HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings';

/// The per-user proxy of Windows, in the registry.
Future<SettingsChange> windowsProxyChange(
  CommandRunner run, {
  required int httpPort,
  required int socksPort,
}) async {
  final result = await run(['reg', 'query', _internetSettings]);
  final before = {
    //     ProxyEnable    REG_DWORD    0x0
    for (final match in RegExp(
      r'^\s+(\S+)\s+(REG_\w+)[ \t]*(.*?)\s*$',
      multiLine: true,
    ).allMatches('${result.stdout}'))
      match[1]!: (type: match[2]!, data: match[3]!),
  };
  Command set(String name, String type, String data) => [
    'reg',
    'add',
    _internetSettings,
    '/v',
    name,
    '/t',
    type,
    '/d',
    data,
    '/f',
  ];
  Command delete(String name) => [
    'reg',
    'delete',
    _internetSettings,
    '/v',
    name,
    '/f',
  ];
  Command putBack(String name) => switch (before[name]) {
    final value? when value.data.isNotEmpty => set(
      name,
      value.type,
      value.data,
    ),
    _ => delete(name),
  };
  // An automatic configuration script would win over the address.
  final hasScript = before['AutoConfigURL']?.data.isNotEmpty ?? false;
  return SettingsChange(
    [
      set(
        'ProxyServer',
        'REG_SZ',
        httpPort != 0 ? '127.0.0.1:$httpPort' : 'socks=127.0.0.1:$socksPort',
      ),
      set('ProxyOverride', 'REG_SZ', 'localhost;127.*;<local>'),
      set('ProxyEnable', 'REG_DWORD', '1'),
      if (hasScript) delete('AutoConfigURL'),
    ],
    [
      putBack('ProxyServer'),
      putBack('ProxyOverride'),
      putBack('ProxyEnable'),
      if (hasScript) putBack('AutoConfigURL'),
    ],
  );
}

// ------------------------------------------------------------------- general

/// Whether this app may change the proxy settings, and knows how to.
Future<bool> canSetSystemProxy({CommandRunner run = runCommand}) async {
  if (Platform.isWindows) return true;
  if (Platform.isMacOS) return !isSandboxed;
  return await gnomeProxyChange(run, httpPort: 1, socksPort: 1) != null ||
      await kdeProxyChange(run, httpPort: 1, socksPort: 1) != null;
}

/// Whether the macOS App Sandbox holds this app. It allows neither changing
/// system settings nor asking for administrator rights.
final isSandboxed =
    Platform.isMacOS &&
    Platform.environment.containsKey('APP_SANDBOX_CONTAINER_ID');

/// The change that makes programs use the local ports; null when this desktop
/// has no proxy settings that are known here.
Future<SettingsChange?> systemProxyChange({
  required int httpPort,
  required int socksPort,
  CommandRunner run = runCommand,
}) async {
  if (Platform.isMacOS) {
    return macProxyChange(run, httpPort: httpPort, socksPort: socksPort);
  }
  if (Platform.isWindows) {
    return windowsProxyChange(run, httpPort: httpPort, socksPort: socksPort);
  }
  final changes = [
    ?await gnomeProxyChange(run, httpPort: httpPort, socksPort: socksPort),
    ?await kdeProxyChange(run, httpPort: httpPort, socksPort: socksPort),
  ];
  if (changes.isEmpty) return null;
  return SettingsChange(
    [for (final change in changes) ...change.apply],
    [for (final change in changes) ...change.restore],
  );
}

/// Holds a [SettingsChange] in place.
///
/// The way back does not depend on this app: a helper process waits until its
/// standard input closes, which also happens when the app is killed, and then
/// restores.
class AppliedSettings {
  AppliedSettings._(this._helper);

  final Process _helper;

  /// Applies [change]. The helper deletes [record] once the old settings are
  /// back. Throws a [ProcessException] when a command fails; what was already
  /// changed is restored first.
  static Future<AppliedSettings> apply(
    SettingsChange change, {
    required String record,
  }) async {
    final Command command;
    if (Platform.isWindows) {
      command = powerShell(
        [
          r'[Console]::In.ReadToEnd() | Out-Null',
          for (final step in change.restore) psLine(step),
          'Remove-Item -Force ${psQuote(record)}',
        ].join('\n'),
      );
    } else {
      command = [
        '/bin/sh',
        '-c',
        [
          "trap '' HUP INT TERM",
          'cat >/dev/null',
          for (final step in change.restore) shLine(step),
          'rm -f ${shQuote(record)}',
        ].join('\n'),
      ];
    }
    final helper = await Process.start(command.first, command.sublist(1));
    helper.stdout.drain<void>().ignore();
    helper.stderr.drain<void>().ignore();
    final applied = AppliedSettings._(helper);
    for (final step in change.apply) {
      final result = await runCommand(step);
      if (result.exitCode == 0) continue;
      await applied.restore();
      throw ProcessException(
        step.first,
        step.sublist(1),
        '${result.stderr}${result.stdout}'.trim(),
        result.exitCode,
      );
    }
    if (Platform.isWindows) refreshInternetSettings();
    return applied;
  }

  /// Puts the previous settings back.
  Future<void> restore() async {
    try {
      await _helper.stdin.close();
    } on Object {
      // The helper is gone; the record is still there for the next start.
    }
    await _helper.exitCode.timeout(
      const Duration(seconds: 20),
      onTimeout: () => -1,
    );
    if (Platform.isWindows) refreshInternetSettings();
  }
}
