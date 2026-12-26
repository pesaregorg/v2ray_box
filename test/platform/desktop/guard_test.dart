/// Nothing may outlive the app: cores end and settings come back, whatever
/// happens to the app.
@TestOn('!windows')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:v2ray_box/src/platform/desktop/core_process.dart';
import 'package:v2ray_box/src/platform/desktop/run_directory.dart';
import 'package:v2ray_box/src/platform/desktop/shell.dart';
import 'package:v2ray_box/src/platform/desktop/system_settings.dart';

void main() {
  late Directory temp;

  setUp(() async {
    // A space and a quote, as in "Application Support" and in worse names.
    temp = await Directory.systemTemp.createTemp("v2ray box's ");
  });
  tearDown(() => temp.delete(recursive: true));

  Future<bool> isRunning(int pid) async =>
      (await Process.run('kill', ['-0', '$pid'])).exitCode == 0;

  Future<void> until(FutureOr<bool> Function() condition) async {
    for (var i = 0; i < 150; i++) {
      if (await condition()) return;
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    fail('timed out');
  }

  Future<int> readPid(String path) async =>
      int.parse((await File(path).readAsString()).trim());

  group('piped core', () {
    Future<PipedCore> start(
      String script, {
      String config = 'x',
      void Function(String)? onLine,
    }) => PipedCore.start(
      '/bin/sh',
      ['-c', script],
      config,
      pidFile: '${temp.path}/pid',
      onLine: onLine,
    );

    test('gets exactly the configuration, then the end of input', () async {
      final config = '{"name": "نام %s \\n"}\n' * 5000;
      final core = await start('cat >"${temp.path}/copy"', config: config);
      expect(await core.exitCode, 0);
      expect(
        await File('${temp.path}/copy').readAsString(),
        config.trimRight(),
      );
    });

    test('reports output and exit code', () async {
      final lines = <String>[];
      final core = await start(
        'cat >/dev/null; echo one; echo "FATAL two" >&2; echo three; exit 23',
        onLine: lines.add,
      );
      expect(await core.exitCode, 23);
      expect(lines, unorderedEquals(['one', 'FATAL two', 'three']));
      expect(core.lastWords, 'FATAL two');
    });

    test('stops, also when it ignores the polite request', () async {
      final core = await start("trap '' TERM; while :; do sleep 0.1; done");
      await until(() => File('${temp.path}/pid').existsSync());
      final pid = await readPid('${temp.path}/pid');
      expect(await isRunning(pid), isTrue);
      await core.stop();
      expect(core.hasExited, isTrue);
      expect(await isRunning(pid), isFalse);
    });

    test('that does not exist ends with an explanation', () async {
      final core = await PipedCore.start(
        '${temp.path}/nothing',
        [],
        'config',
        pidFile: '${temp.path}/pid',
      );
      expect(await core.exitCode, isNot(0));
      expect(core.lastWords, contains('nothing'));
    });
  });

  test('a killed app takes its core with it and restores settings', () async {
    final dart =
        '${Platform.resolvedExecutable.split('/bin/cache/').first}'
        '/bin/cache/dart-sdk/bin/dart';
    final marker = "${temp.path}/it's set";
    final app = await Process.start(dart, [
      'test/platform/desktop/killed_app.dart',
      temp.path,
      marker,
      '/bin/sh',
      '-c',
      'while :; do sleep 0.1; done',
    ]);
    app.stderr.transform(utf8.decoder).listen(stderr.write);
    await app.stdout.first;
    expect(File(marker).existsSync(), isTrue);
    final run = '${temp.path}/run/${app.pid}';
    await until(() => File('$run/core.pid').existsSync());
    final core = await readPid('$run/core.pid');
    expect(await isRunning(core), isTrue);

    app.kill(ProcessSignal.sigkill);
    await until(() async => !await isRunning(core));
    await until(() => !File(marker).existsSync());
    await until(() => !File('$run/restore.json').existsSync());

    // The next start removes the files.
    await RunDirectory.open(temp.path);
    expect(Directory(run).existsSync(), isFalse);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('the next start repairs what a power cut left', () async {
    // No process has this id: it is above every system's limit.
    final left = Directory('${temp.path}/run/99999999');
    await left.create(recursive: true);
    final marker = File('${temp.path}/marker')..createSync();
    await File('${left.path}/restore.json').writeAsString(
      jsonEncode([
        ['false'],
        ['/no/such/program'],
        ['rm', marker.path],
      ]),
    );
    // Not a core, so it must survive.
    final stranger = await Process.start('sleep', ['30']);
    await File('${left.path}/core.pid').writeAsString('${stranger.pid}');

    final run = await RunDirectory.open(temp.path);
    expect(marker.existsSync(), isFalse);
    expect(left.existsSync(), isFalse);
    expect(await isRunning(stranger.pid), isTrue);
    stranger.kill();
    final mode = (await Directory('${temp.path}/run').stat()).modeString();
    expect(mode, 'rwx------');
    expect(run.path, '${temp.path}/run/$pid');
  });

  test('a failing change is undone', () async {
    final marker = File('${temp.path}/marker')..createSync();
    final run = await RunDirectory.open(temp.path);
    await expectLater(
      run.applySettings(
        SettingsChange(
          [
            ['rm', marker.path],
            ['sh', '-c', 'echo "not allowed" >&2; exit 4'],
          ],
          [
            ['touch', marker.path],
          ],
        ),
      ),
      throwsA(
        isA<ProcessException>().having(
          (e) => e.message,
          'message',
          'not allowed',
        ),
      ),
    );
    expect(marker.existsSync(), isTrue);
    expect(File(run.restoreRecord).existsSync(), isFalse);
  });

  group('elevated script', () {
    late ElevatedFiles files;
    late String set;

    setUp(() async {
      files = ElevatedFiles(temp.path);
      set = '${temp.path}/set';
      for (final path in [files.config, files.alive, files.log]) {
        await File(path).writeAsString('');
      }
    });

    /// Without elevation: everything but the password prompt.
    Future<ElevatedCore> start(
      String core, {
      int? appPid,
      void Function(String)? onLine,
    }) async {
      final id = int.parse('${(await Process.run('id', ['-u'])).stdout}');
      return ElevatedCore.start(
        unixElevatedScript(
          ['/bin/sh', '-c', core],
          files: files,
          appPid: appPid ?? pid,
          userId: id,
          workDirectory: temp.path,
          settings: SettingsChange(
            [
              ['touch', set],
            ],
            [
              ['rm', set],
            ],
          ),
        ),
        elevator: (script) => ['/bin/sh', '-c', script],
        files: files,
        onLine: onLine,
      );
    }

    const forever = 'echo up; while :; do sleep 0.1; done';

    test('runs until the app stops it', () async {
      final lines = <String>[];
      final core = await start(forever, onLine: lines.add);
      await until(() => core.wasLaunched && lines.isNotEmpty);
      expect(File(set).existsSync(), isTrue);
      final id = await readPid(files.pid);
      expect(await isRunning(id), isTrue);
      await core.stop();
      expect(core.hasExited, isTrue);
      expect(await isRunning(id), isFalse);
      expect(File(set).existsSync(), isFalse);
      expect(File(files.config).existsSync(), isFalse);
    });

    test('ends when the app is gone', () async {
      final app = await Process.start('sleep', ['30']);
      final core = await start(forever, appPid: app.pid);
      await until(() => core.wasLaunched);
      final id = await readPid(files.pid);
      app.kill();
      await app.exitCode;
      await core.exitCode.timeout(const Duration(seconds: 10));
      expect(await isRunning(id), isFalse);
      expect(File(set).existsSync(), isFalse);
    });

    test('reports a core that ends by itself', () async {
      final core = await start('echo FATAL no device; exit 5');
      expect(await core.exitCode, 5);
      expect(core.lastWords, 'FATAL no device');
      expect(core.wasLaunched, isTrue);
      expect(File(set).existsSync(), isFalse);
    });

    test('does nothing when the app gave up during the prompt', () async {
      await File(files.alive).delete();
      final core = await start('touch "${temp.path}/ran"');
      expect(await core.exitCode, 1);
      expect(core.wasLaunched, isFalse);
      expect(File('${temp.path}/ran').existsSync(), isFalse);
    });

    test('the exit code survives osascript', () async {
      await File(files.pid).writeAsString('1');
      final core = await ElevatedCore.start(
        'exit 23',
        elevator: (script) => [
          'osascript',
          '-e',
          'on run argv',
          '-e',
          'do shell script (item 1 of argv)',
          '-e',
          'end run',
          script,
        ],
        files: files,
      );
      expect(await core.exitCode, 23);
    }, testOn: 'mac-os');

    test('a refusal carries the reason', () async {
      final core = await ElevatedCore.start(
        '',
        elevator: (_) => ['sh', '-c', 'echo "User canceled." >&2; exit 1'],
        files: files,
      );
      await core.exitCode;
      expect(core.wasLaunched, isFalse);
      expect(core.refusal, 'User canceled.');
    });

    test('long output does not pile up on the disk', () async {
      var lines = 0;
      final core = await start(
        'i=0; while [ \$i -lt 40000 ]; do '
        'echo "a line of forty characters, more or less"; i=\$((i+1)); done; '
        'sleep 1; echo last; sleep 1',
        onLine: (_) => lines++,
      );
      await core.exitCode.timeout(const Duration(seconds: 30));
      expect(core.lastWords, 'last');
      expect(lines, greaterThan(30000));
      expect(File(files.log).lengthSync(), lessThan(1 << 20));
    });
  });

  test('quoting survives a real shell', () async {
    const words = ['plain', 'with space', "it's", r'$HOME `id` "x" \', ''];
    final result = await Process.run('/bin/sh', [
      '-c',
      shLine(['printf', '%s\n', ...words]),
    ]);
    expect(const LineSplitter().convert('${result.stdout}'), words);
  });
}
