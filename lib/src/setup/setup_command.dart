import 'dart:io';
import 'dart:isolate';

import 'core_release.dart';
import 'runner_project.dart';

/// Why the setup did not work, for the developer who runs it.
class SetupException implements Exception {
  /// Creates an exception with a complete sentence.
  const SetupException(this.message);

  /// The sentence.
  final String message;

  @override
  String toString() => message;
}

const _usage =
    '''
Usage: dart run v2ray_box:setup <platform> [options]

Run in the directory of a Flutter app.

macos, windows, linux
  Downloads the official releases of Xray-core $xrayVersion and
  sing-box $singboxVersion, checks them, and makes the app bundle them. Run it
  after adding or upgrading v2ray_box, and on every machine that builds the
  app: the downloads go to <platform>/cores, which git ignores.

  --arch x64|arm64|universal  Processor (default: this computer's; on macOS
                              universal, which is what Flutter builds)
  --core xray|sing-box        Bundle one core only (default: both)
  --force                     Download again

android, ios
  Builds the cores from source; see the guide for what that needs. Options
  after -- are passed on to the build scripts. For ios it also copies the
  packet tunnel sources into ios/XrayTunnel and ios/SingboxTunnel; copy them
  again after every upgrade of v2ray_box.

  --core xray|sing-box        Build one core only (default: both)
  --sources-only              ios: copy the sources without building
  --aux                       ios: also copy the sources that put sing-box
                              into the app itself (real-delay ping)
''';

/// Runs the tool with command line [arguments] for the Flutter app in [app].
Future<void> runSetup(
  List<String> arguments, {
  required Directory app,
  void Function(String line) print = _print,
}) async {
  final own = [...arguments.takeWhile((a) => a != '--')];
  final passedOn = [...arguments.skip(own.length + 1)];
  String? option(String name) {
    final at = own.indexOf(name);
    if (at == -1) return null;
    if (at + 1 == own.length) throw SetupException('$name needs a value');
    final value = own[at + 1];
    own.removeRange(at, at + 2);
    return value;
  }

  if (own.isEmpty || own.contains('--help') || own.contains('-h')) {
    print(_usage);
    return;
  }
  final arch = option('--arch');
  final core = option('--core');
  final force = own.remove('--force');
  final sourcesOnly = own.remove('--sources-only');
  final aux = own.remove('--aux');
  if (own.length != 1) {
    throw SetupException('Unknown arguments: ${own.join(' ')}\n\n$_usage');
  }
  if (core != null && core != 'xray' && core != 'sing-box') {
    throw SetupException('Unknown core "$core"');
  }
  final platform = own.single;
  if (!const [
    'macos',
    'windows',
    'linux',
    'android',
    'ios',
  ].contains(platform)) {
    throw SetupException('Unknown platform "$platform"\n\n$_usage');
  }
  if (!File('${app.path}/pubspec.yaml').existsSync()) {
    throw SetupException('No pubspec.yaml in ${app.path}');
  }
  if (!Directory('${app.path}/$platform').existsSync()) {
    throw SetupException(
      'The app has no $platform directory; create it with '
      '"flutter create --platforms=$platform ."',
    );
  }

  switch (platform) {
    case 'macos' || 'windows' || 'linux':
      final archs = switch (arch) {
        null => platform == 'macos' ? ['arm64', 'x64'] : [_hostArch()],
        'universal' when platform == 'macos' => ['arm64', 'x64'],
        'x64' || 'arm64' => [arch],
        _ => throw SetupException('Unknown processor "$arch" for $platform'),
      };
      await _bundleCores(app, platform, archs, core, force, print);
    case 'android' || 'ios':
      if (arch != null) {
        throw SetupException('--arch does not apply to $platform');
      }
      if ((sourcesOnly || aux) && platform != 'ios') {
        throw const SetupException(
          '--sources-only and --aux only apply to ios',
        );
      }
      if (!sourcesOnly) await _buildCores(app, platform, core, passedOn);
      if (platform == 'ios') {
        await _runScript(platform, 'copy_ios_tunnel.sh', [
          '--project-root',
          app.absolute.path,
          if (core != 'sing-box') 'xray',
          if (core != 'xray') 'singbox',
          if (aux) 'aux',
        ]);
      }
  }
}

void _print(String line) => stdout.writeln(line);

String _hostArch() =>
    Platform.version.contains(RegExp('_arm64|_aarch64')) ? 'arm64' : 'x64';

// ------------------------------------------------------------------- desktop

Future<void> _bundleCores(
  Directory app,
  String platform,
  List<String> archs,
  String? core,
  bool force,
  void Function(String) print,
) async {
  final project = platform == 'macos'
      ? File('${app.path}/macos/Runner.xcodeproj/project.pbxproj')
      : File('${app.path}/$platform/CMakeLists.txt');
  if (!project.existsSync()) {
    throw SetupException('${project.path} is missing');
  }
  final before = await project.readAsString();
  final after = platform == 'macos'
      ? patchXcodeProject(before)
      : patchCMake(before, platform);

  final cores = Directory('${app.path}/$platform/cores');
  final stamp = File('${cores.path}/.version');
  final wanted = [
    'xray $xrayVersion',
    'sing-box $singboxVersion',
    'arch ${archs.join(' ')}',
    'core ${core ?? 'both'}',
  ].join('\n');
  if (!force && stamp.existsSync() && await stamp.readAsString() == wanted) {
    print('$platform/cores is up to date.');
  } else {
    final work = await Directory.systemTemp.createTemp('v2ray_box_setup');
    try {
      await _fetch(work, cores, platform, archs, core, print);
    } finally {
      await work.delete(recursive: true);
    }
    await File('${cores.path}/.gitignore').writeAsString('*\n');
    await stamp.writeAsString(wanted);
    print('Wrote $platform/cores.');
  }

  if (after != before) {
    await project.writeAsString(after);
    print('Changed ${project.path}: commit this.');
  }
  if (platform == 'macos') _checkEntitlements(app, print);
}

/// Downloads into [work] and moves the needed files to [cores].
Future<void> _fetch(
  Directory work,
  Directory cores,
  String platform,
  List<String> archs,
  String? only,
  void Function(String) print,
) async {
  final suffix = platform == 'windows' ? '.exe' : '';
  final unpacked = <String, List<Directory>>{};
  for (final arch in archs) {
    for (final release in coreReleases[(platform, arch)]!) {
      if (only != null && release.core != only) continue;
      print('Downloading ${release.fileName}');
      final archive = File('${work.path}/${release.fileName}');
      await _download(release.url, archive);
      final actual = await sha256Of(archive);
      if (actual != release.sha256) {
        throw SetupException(
          '${release.fileName} is not the expected file (SHA-256 $actual). '
          'Nothing was installed.',
        );
      }
      final directory = Directory('${work.path}/${release.core}-$arch');
      await directory.create();
      await _unpack(archive, directory);
      (unpacked[release.core] ??= []).add(directory);
    }
  }

  if (cores.existsSync()) await cores.delete(recursive: true);
  await cores.create();
  for (final MapEntry(key: core, value: directories) in unpacked.entries) {
    final executable = '${cores.path}/$core$suffix';
    final parts = [for (final d in directories) '${d.path}/$core$suffix'];
    if (parts.length == 1) {
      await File(parts.single).copy(executable);
    } else {
      await _run(['lipo', '-create', ...parts, '-output', executable]);
    }
    if (!Platform.isWindows) await _run(['chmod', '755', executable]);
    for (final (name, target) in [
      ('LICENSE', 'LICENSE-$core'),
      for (final name in const [
        'geoip.dat',
        'geosite.dat',
        'wintun.dll',
        'LICENSE-Wintun',
        'libcronet.dll',
        'libcronet.so',
      ])
        (name, name),
    ]) {
      final file = File('${directories.first.path}/$name');
      if (file.existsSync()) await file.copy('${cores.path}/$target');
    }
  }
}

Future<void> _download(String url, File target) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 30);
  try {
    for (var attempt = 1; ; attempt++) {
      try {
        final response = await (await client.getUrl(Uri.parse(url))).close();
        if (response.statusCode != HttpStatus.ok) {
          throw HttpException('status ${response.statusCode}');
        }
        await response.pipe(target.openWrite());
        return;
      } on IOException catch (e) {
        if (attempt == 3) throw SetupException('Cannot download $url: $e');
      }
    }
  } finally {
    client.close(force: true);
  }
}

/// SHA-256 of [file], through the tool that every system has.
Future<String> sha256Of(File file) async {
  final output = await _run(switch (Platform.operatingSystem) {
    'macos' => ['shasum', '-a', '256', file.path],
    'windows' => ['certutil', '-hashfile', file.path, 'SHA256'],
    _ => ['sha256sum', file.path],
  });
  final match = RegExp(
    r'^\\?([0-9a-fA-F]{64})\b',
    multiLine: true,
  ).firstMatch(output);
  if (match == null) throw SetupException('Cannot read a checksum: $output');
  return match[1]!.toLowerCase();
}

/// Unpacks [archive]; a single directory at its top is left out.
Future<void> _unpack(File archive, Directory target) async {
  if (!archive.path.endsWith('.zip')) {
    await _run([
      'tar',
      '-xzf',
      archive.path,
      '-C',
      target.path,
      '--strip-components=1',
    ]);
    return;
  }
  // GNU tar does not read zip files; Flutter needs `unzip` there anyway.
  await _run(
    Platform.isLinux
        ? ['unzip', '-q', archive.path, '-d', target.path]
        : ['tar', '-xf', archive.path, '-C', target.path],
  );
  final entries = await target.list().toList();
  if (entries case [final Directory top]) {
    await for (final entry in top.list()) {
      await entry.rename('${target.path}/${entry.uri.pathSegments.last}');
    }
  }
}

Future<String> _run(List<String> command) async {
  final ProcessResult result;
  try {
    result = await Process.run(command.first, command.sublist(1));
  } on ProcessException {
    throw SetupException('This needs the program "${command.first}"');
  }
  if (result.exitCode != 0) {
    throw SetupException('${command.join(' ')} failed: ${result.stderr}');
  }
  return '${result.stdout}';
}

/// Says what the App Sandbox prevents. Whether to leave it is the developer's
/// decision.
void _checkEntitlements(Directory app, void Function(String) print) {
  final sandboxed = [
    for (final name in ['DebugProfile', 'Release'])
      if (File('${app.path}/macos/Runner/$name.entitlements') case final file
          when file.existsSync() &&
              RegExp(
                r'com\.apple\.security\.app-sandbox</key>\s*<true/>',
              ).hasMatch(file.readAsStringSync()))
        '$name.entitlements',
  ];
  if (sandboxed.isEmpty) return;
  print(
    'Note: the App Sandbox is on in ${sandboxed.join(' and ')}. It allows '
    'neither VPN mode nor the system proxy. To use them, set '
    'com.apple.security.app-sandbox to false; the app is then distributed '
    'outside the Mac App Store.',
  );
}

// -------------------------------------------------------------------- mobile

Future<void> _buildCores(
  Directory app,
  String platform,
  String? core,
  List<String> options,
) async {
  for (final name in ['xray', 'singbox']) {
    if (core != null && core.replaceAll('-', '') != name) continue;
    await _runScript(platform, 'build_${platform}_lib$name.sh', [
      '--project-root',
      app.absolute.path,
      ...options,
    ]);
  }
}

/// Runs a script of this package's `scripts` directory to its end.
Future<void> _runScript(
  String platform,
  String name,
  List<String> arguments,
) async {
  final library = await Isolate.resolvePackageUri(
    Uri.parse('package:v2ray_box/v2ray_box.dart'),
  );
  if (library == null) {
    throw const SetupException('Cannot find the v2ray_box package');
  }
  final script = File.fromUri(
    library.resolve(
      '../scripts/${platform == 'ios' ? 'apple' : platform}/$name',
    ),
  );
  if (!script.existsSync()) {
    throw SetupException('${script.path} is missing from the package');
  }
  // Through bash, because pub does not keep the permission to execute.
  final process = await Process.start('bash', [
    script.path,
    ...arguments,
  ], mode: ProcessStartMode.inheritStdio);
  if (await process.exitCode != 0) {
    throw SetupException('${script.path} failed');
  }
}
