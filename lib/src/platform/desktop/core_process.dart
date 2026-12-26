import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../models/core_engine.dart';
import 'shell.dart';
import 'system_settings.dart';
import 'win32.dart';

/// How long a core gets to close its connections before it is killed.
const _patience = 5;

/// A core that was started by this app.
abstract class CoreProcess {
  final _output = <String>[];

  /// Completes when the core is gone, after its last output was read.
  Future<int> get exitCode;

  /// True once [exitCode] completed.
  bool hasExited = false;

  /// Ends the core and waits until it is gone.
  Future<void> stop();

  void Function(String line)? _onLine;

  void _line(String line) {
    if (line.trim().isEmpty) return;
    if (_output.length == 40) _output.removeAt(0);
    _output.add(line);
    _onLine?.call(line);
  }

  /// The core's own words on why it ended: its last error line, or else the
  /// last thing it said.
  String get lastWords =>
      _output
          .where((l) => l.contains(RegExp('FATAL|Failed to start|panic:')))
          .lastOrNull ??
      _output.lastOrNull ??
      'the core ended without a message';
}

/// Arguments that make [engine] run the configuration in [file], or on its
/// standard input.
List<String> coreArguments(
  CoreEngine engine, {
  required String workDirectory,
  String? file,
}) => switch (engine) {
  CoreEngine.xray => ['run', '-c', file ?? 'stdin:'],
  CoreEngine.singbox => [
    'run',
    '-c',
    file ?? 'stdin',
    '-D',
    workDirectory,
    '--disable-color',
  ],
};

/// A core that runs as the current user. The configuration travels through its
/// standard input and never touches the disk.
class PipedCore extends CoreProcess {
  PipedCore._(this._process, this._pidFile);

  final Process _process;
  final String _pidFile;

  @override
  late final Future<int> exitCode;

  /// $1: length of the configuration, $2: pid file, then the core's command.
  ///
  /// The core gets the first $1 bytes of standard input. The rest of it never
  /// comes: it is a lifeline that closes when the app stops the core and when
  /// the app itself is gone, even if it was killed. The configuration is read
  /// completely before anything else reads from there.
  static const _script =
      '''
size=\$1; pid_file=\$2; shift 2
config=\$(head -c "\$size")
exec 3<&0 4>&2 2>/dev/null
printf '%s' "\$config" | "\$@" 2>&4 3<&- 4>&- &
core=\$!
echo \$core >"\$pid_file"
(
  trap '' HUP INT TERM
  cat <&3
  kill -TERM \$core
  n=0
  while kill -0 \$core && [ \$n -lt ${_patience * 5} ]; do sleep 0.2; n=\$((n+1)); done
  kill -KILL \$core
) >/dev/null 4>&- &
guard=\$!
wait \$core
code=\$?
kill -KILL \$guard
exit \$code
''';

  /// Starts [executable]. Its process id is written to [pidFile].
  static Future<PipedCore> start(
    String executable,
    List<String> arguments,
    String config, {
    required String pidFile,
    void Function(String line)? onLine,
  }) async {
    final bytes = utf8.encode(config);
    final process = Platform.isWindows
        ? await Process.start(executable, arguments)
        : await Process.start('/bin/sh', [
            '-c',
            _script,
            'v2ray_box',
            '${bytes.length}',
            pidFile,
            executable,
            ...arguments,
          ]);
    final core = PipedCore._(process, pidFile).._onLine = onLine;
    if (Platform.isWindows) {
      endWithApp(process.pid);
      await File(pidFile).writeAsString('${process.pid}');
    }
    final output = Future.wait([
      for (final stream in [process.stdout, process.stderr])
        stream
            .transform(const Utf8Decoder(allowMalformed: true))
            .transform(const LineSplitter())
            .forEach(core._line),
    ]);
    core.exitCode = () async {
      final code = await process.exitCode;
      await output.timeout(const Duration(seconds: 1), onTimeout: () => []);
      core.hasExited = true;
      unawaited(core._closeStdin());
      return code;
    }();
    // A core that rejects its arguments is gone before it reads anything.
    process.stdin.done.ignore();
    try {
      process.stdin.add(bytes);
      await process.stdin.flush();
      if (Platform.isWindows) await process.stdin.close();
    } on Object {
      // Its exit says more than a broken pipe does.
    }
    return core;
  }

  Future<void> _closeStdin() async {
    try {
      await _process.stdin.close();
    } on Object {
      // Broken pipe: the core is gone.
    }
  }

  @override
  Future<void> stop() async {
    if (Platform.isWindows) {
      _process.kill();
    } else {
      unawaited(_closeStdin());
    }
    await exitCode.timeout(
      const Duration(seconds: _patience + 5),
      onTimeout: () async {
        // The wrapper did not do its job.
        final pid = int.tryParse(
          await File(_pidFile).readAsString().catchError((_) => ''),
        );
        if (pid != null) Process.killPid(pid, ProcessSignal.sigkill);
        _process.kill(ProcessSignal.sigkill);
        return -1;
      },
    );
    await deleteFile(_pidFile);
  }
}

/// Turns a script into the command that runs it as administrator, and that
/// ends when the script ends.
typedef Elevator = Command Function(String script);

/// The system's own way to ask for administrator rights. [prompt] is shown on
/// macOS; `pkexec` and Windows have their own text.
Command elevate(String script, {required String prompt}) {
  if (Platform.isMacOS) {
    // As arguments, so that neither text needs AppleScript quoting.
    return [
      'osascript',
      '-e',
      'on run argv',
      '-e',
      'do shell script (item 1 of argv) with prompt (item 2 of argv) '
          'with administrator privileges',
      '-e',
      'end run',
      script,
      prompt,
    ];
  }
  if (Platform.isWindows) {
    final inner = powerShell(script);
    return powerShell('''
try {
  \$p = Start-Process -FilePath ${psQuote(inner.first)} -ArgumentList ${inner.skip(1).map(psQuote).join(',')} -Verb RunAs -WindowStyle Hidden -Wait -PassThru
  exit \$p.ExitCode
} catch { [Console]::Error.WriteLine(\$_.Exception.Message); exit 1 }
''');
  }
  return ['pkexec', '/bin/sh', '-c', script];
}

/// Files through which the app and an elevated core talk, all in one private
/// directory. An elevated process has no pipe to the app and cannot be
/// signalled by it.
class ElevatedFiles {
  /// The files in [directory].
  ElevatedFiles(this.directory);

  /// Absolute path.
  final String directory;

  /// The configuration; deleted once the core runs.
  String get config => '$directory/config.json';

  /// Written when the core was launched, which proves that the user agreed.
  String get pid => '$directory/elevated.pid';

  /// The core keeps running while this exists.
  String get alive => '$directory/alive';

  /// What the core says.
  String get log => '$directory/core.log';

  /// Windows cannot send both outputs to one file.
  String get errors => '$directory/core.err.log';
}

/// The administrator's part on macOS and Linux: runs [command], ends it when
/// the `alive` file or process [appPid] is gone, and undoes [settings], after
/// which [record] is no longer needed.
String unixElevatedScript(
  Command command, {
  required ElevatedFiles files,
  required int appPid,
  required int userId,
  required String workDirectory,
  SettingsChange settings = const SettingsChange([], []),
  String? record,
}) =>
    '''
trap '' HUP INT TERM
alive=${shQuote(files.alive)}
[ -e "\$alive" ] || exit 1
cd /
${settings.apply.map(shLine).join('\n')}
(trap - HUP INT TERM; exec ${shLine(command)}) >>${shQuote(files.log)} 2>&1 </dev/null &
core=\$!
echo \$core >${shQuote(files.pid)}
while kill -0 \$core 2>/dev/null && [ -e "\$alive" ] && kill -0 $appPid 2>/dev/null; do sleep 0.5; done
kill -TERM \$core 2>/dev/null
n=0
while kill -0 \$core 2>/dev/null && [ \$n -lt ${_patience * 5} ]; do sleep 0.2; n=\$((n+1)); done
kill -KILL \$core 2>/dev/null
wait \$core
code=\$?
${settings.restore.map(shLine).join('\n')}
rm -f ${shLine([files.config, files.alive, ?record])}
chown -R $userId ${shLine([workDirectory, files.directory])}
exit \$code
''';

/// The administrator's part on Windows; see [unixElevatedScript].
String windowsElevatedScript(
  Command command, {
  required ElevatedFiles files,
  required int appPid,
}) {
  // Start-Process joins its arguments without quoting them.
  final arguments = command.skip(1).map((a) => psQuote('"$a"')).join(',');
  final alive = psQuote(files.alive);
  return '''
if (!(Test-Path $alive)) { exit 1 }
\$core = Start-Process -FilePath ${psQuote(command.first)} -ArgumentList $arguments -WindowStyle Hidden -PassThru -RedirectStandardOutput ${psQuote(files.log)} -RedirectStandardError ${psQuote(files.errors)}
\$null = \$core.Handle
Set-Content -Path ${psQuote(files.pid)} -Value \$core.Id
while (!\$core.HasExited -and (Test-Path $alive) -and (Get-Process -Id $appPid -ErrorAction SilentlyContinue)) { Start-Sleep -Milliseconds 500 }
if (!\$core.HasExited) { \$core.Kill() }
\$core.WaitForExit()
Remove-Item -Force -ErrorAction SilentlyContinue ${psQuote(files.config)},$alive
exit \$core.ExitCode
''';
}

/// A core that runs as administrator behind a small script that watches this
/// app. See [ElevatedFiles] for how the two talk.
class ElevatedCore extends CoreProcess {
  ElevatedCore._(this._launcher, this._files);

  final Process _launcher;
  final ElevatedFiles _files;
  final _errors = StringBuffer();
  var _readable = <String, int>{};
  Timer? _reader;

  @override
  late final Future<int> exitCode;

  /// Whether the user agreed and the core was launched.
  bool get wasLaunched => File(_files.pid).existsSync();

  /// What the elevation tool said when it did not launch the core.
  String get refusal => '$_errors'.trim();

  /// Runs [script] through [elevator]. The files must be in place.
  static Future<ElevatedCore> start(
    String script, {
    required Elevator elevator,
    required ElevatedFiles files,
    void Function(String line)? onLine,
  }) async {
    final command = elevator(script);
    final launcher = await Process.start(command.first, command.sublist(1));
    final core = ElevatedCore._(launcher, files).._onLine = onLine;
    launcher.stdout.drain<void>().ignore();
    final errors = launcher.stderr
        .transform(const Utf8Decoder(allowMalformed: true))
        .forEach(core._errors.write);
    core._reader = Timer.periodic(
      const Duration(milliseconds: 500),
      (_) => core._readLogs(),
    );
    core.exitCode = () async {
      final code = await launcher.exitCode;
      await errors.timeout(const Duration(seconds: 1), onTimeout: () {});
      core._reader?.cancel();
      core._readLogs(last: true);
      core.hasExited = true;
      // `osascript` always ends with 1 and writes the script's own exit code
      // at the end of its message: "... execution error: ... (23)".
      final inner = core.wasLaunched && code == 1
          ? RegExp(
              r'execution error: .*\((\d+)\)\s*$',
              dotAll: true,
            ).firstMatch('${core._errors}')
          : null;
      return inner == null ? code : int.parse(inner[1]!);
    }();
    return core;
  }

  void _readLogs({bool last = false}) {
    for (final path in [_files.log, _files.errors]) {
      try {
        _readLog(path, last: last);
      } on FileSystemException {
        // Not there (yet), or locked for a moment.
      }
    }
  }

  void _readLog(String path, {required bool last}) {
    final file = File(path);
    if (!file.existsSync()) return;
    final offset = _readable[path] ?? 0;
    final reader = file.openSync();
    final List<int> bytes;
    try {
      reader.setPositionSync(offset);
      bytes = reader.readSync(4 << 20);
    } finally {
      reader.closeSync();
    }
    // Only complete lines, except at the end.
    final end = last ? bytes.length : bytes.lastIndexOf(10) + 1;
    if (end == 0) return;
    const LineSplitter()
        .convert(utf8.decode(bytes.sublist(0, end), allowMalformed: true))
        .forEach(_line);
    _readable = {..._readable, path: offset + end};
    // The core appends, so an emptied file starts again at 0. A line written
    // between reading and emptying is lost.
    // ponytail: on Windows the file stays open there and just grows.
    if (offset + end > 1 << 20 && !Platform.isWindows) {
      file.writeAsBytesSync(const []);
      _readable = {..._readable, path: 0};
    }
  }

  @override
  Future<void> stop() async {
    await deleteFile(_files.alive);
    if (!wasLaunched) {
      // Takes an unanswered password prompt away.
      _launcher.kill();
    }
    await exitCode.timeout(
      const Duration(seconds: _patience + 10),
      onTimeout: () => -1,
    );
    await deleteFile(_files.pid);
  }
}
