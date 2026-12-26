import 'dart:convert';
import 'dart:io';

import 'core_process.dart';
import 'shell.dart';
import 'system_settings.dart';

/// The private files of one running app: `<data>/run/<process id>`.
///
/// Each app process has its own, so two windows of an app do not disturb each
/// other, and what a crashed app left behind can be told from what is in use.
class RunDirectory {
  RunDirectory._(this.path);

  /// Absolute path.
  final String path;

  /// Files shared with an elevated core.
  ElevatedFiles get elevated => ElevatedFiles(path);

  /// Process id of the running core.
  String get corePid => '$path/core.pid';

  /// Process id of the auxiliary core.
  String get auxPid => '$path/aux.pid';

  /// Commands that undo a change to the system's settings; there while such a
  /// change is in place.
  String get restoreRecord => '$path/restore.json';

  /// Cleans up after apps that are gone, then makes the directory of this one
  /// in [dataDirectory].
  ///
  /// Call once per process and data directory. A leftover of this very process
  /// comes from a hot restart, which loses the Dart side of a connection.
  static Future<RunDirectory> open(String dataDirectory) async {
    final all = Directory('$dataDirectory/run');
    await all.create(recursive: true);
    await makePrivate(all.path, directory: true);
    await for (final entry in all.list()) {
      if (entry is! Directory) continue;
      final owner = int.tryParse(_fileName(entry.path));
      if (owner == null) continue;
      if (owner != pid && await _isThisApp(owner)) continue;
      await _reap(RunDirectory._(entry.absolute.path));
    }
    final own = Directory('${all.absolute.path}/$pid');
    await own.create();
    return RunDirectory._(own.path);
  }

  static Future<void> _reap(RunDirectory left) async {
    // An elevated core sees this within half a second.
    await deleteFile(left.elevated.alive);
    await deleteFile(left.elevated.config);
    for (final file in [left.corePid, left.auxPid]) {
      final core = await _read(file, int.tryParse);
      // Process ids are used again, so make sure that it is a core.
      if (core != null && RegExp('xray|sing-box').hasMatch(await _name(core))) {
        Process.killPid(core);
      }
    }
    final commands = await _read(
      left.restoreRecord,
      (text) => [
        for (final command in jsonDecode(text) as List)
          (command as List).cast<String>(),
      ],
    );
    for (final command in commands ?? const <Command>[]) {
      try {
        await runCommand(command);
      } on ProcessException {
        // Undo as much as possible.
      }
    }
    try {
      await Directory(left.path).delete(recursive: true);
    } on FileSystemException {
      // An elevated core is still ending; the next start tries again.
    }
  }

  static Future<T?> _read<T>(String path, T? Function(String) parse) async {
    try {
      return parse(await File(path).readAsString());
    } on Object {
      return null;
    }
  }

  static Future<bool> _isThisApp(int pid) async =>
      (await _name(pid)).contains(_fileName(Platform.resolvedExecutable));

  static String _fileName(String path) =>
      path.split(Platform.pathSeparator).last;

  /// Command name of process [pid], or '' when there is none.
  static Future<String> _name(int pid) async {
    try {
      if (Platform.isLinux) {
        return _fileName(await Link('/proc/$pid/exe').target());
      }
      final result = await (Platform.isWindows
          ? runCommand(['tasklist', '/FI', 'PID eq $pid', '/FO', 'CSV', '/NH'])
          : runCommand(['ps', '-o', 'comm=', '-p', '$pid']));
      return _fileName('${result.stdout}'.trim());
    } on Object {
      return '';
    }
  }

  /// Applies [change] and keeps a record of how to undo it for as long as it
  /// is in place.
  Future<AppliedSettings> applySettings(SettingsChange change) async {
    await writePrivateFile(restoreRecord, jsonEncode(change.restore));
    return AppliedSettings.apply(change, record: restoreRecord);
  }
}
