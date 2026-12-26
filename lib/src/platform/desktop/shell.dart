import 'dart:convert';
import 'dart:io';

/// An executable followed by its arguments.
typedef Command = List<String>;

/// Runs a command to its end. Replaced in tests.
typedef CommandRunner = Future<ProcessResult> Function(Command command);

/// Runs [command] and waits for it.
Future<ProcessResult> runCommand(Command command) =>
    Process.run(command.first, command.sublist(1));

/// [text] as one word for a POSIX shell.
String shQuote(String text) => "'${text.replaceAll("'", r"'\''")}'";

/// [command] as a line for a POSIX shell.
String shLine(Command command) => command.map(shQuote).join(' ');

/// [text] as a PowerShell string without expansion.
String psQuote(String text) => "'${text.replaceAll("'", "''")}'";

/// [command] as a line for PowerShell.
String psLine(Command command) => '& ${command.map(psQuote).join(' ')}';

/// The command that runs [script] in Windows PowerShell. The script travels as
/// base64, so nothing in between has to quote it.
Command powerShell(String script) => [
  'powershell.exe',
  '-NoProfile',
  '-NonInteractive',
  '-ExecutionPolicy',
  'Bypass',
  '-EncodedCommand',
  base64Encode([
    for (final unit in script.codeUnits) ...[unit & 0xff, unit >> 8],
  ]),
];

/// Creates or replaces [path] with [text], readable by the user only.
Future<void> writePrivateFile(String path, String text) async {
  final part = File('$path.part');
  await part.writeAsString('');
  await makePrivate(part.path);
  await part.writeAsString(text, flush: true);
  await part.rename(path);
}

/// Takes [path] away from other users. On Windows the per-user application
/// directory already is.
Future<void> makePrivate(String path, {bool directory = false}) async {
  if (Platform.isWindows) return;
  await Process.run('chmod', [directory ? '700' : '600', path]);
}

/// Deletes [path] when it is there.
Future<void> deleteFile(String path) async {
  try {
    await File(path).delete();
  } on FileSystemException {
    // Already gone.
  }
}
