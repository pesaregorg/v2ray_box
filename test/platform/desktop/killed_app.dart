/// Stands in for an app that is killed while it is connected. Run by
/// `guard_test.dart` in a process of its own.
library;

import 'dart:io';

import 'package:v2ray_box/src/platform/desktop/core_process.dart';
import 'package:v2ray_box/src/platform/desktop/run_directory.dart';
import 'package:v2ray_box/src/platform/desktop/system_settings.dart';

/// Arguments: data directory, a file to delete as the "restore" command, a
/// program to run in place of a core, its arguments.
Future<void> main(List<String> arguments) async {
  final [data, marker, executable, ...rest] = arguments;
  final run = await RunDirectory.open(data);
  await run.applySettings(
    SettingsChange(
      [
        ['touch', marker],
      ],
      [
        ['rm', marker],
      ],
    ),
  );
  await PipedCore.start(executable, rest, 'x', pidFile: run.corePid);
  stdout.writeln('ready');
  await Future<void>.delayed(const Duration(minutes: 1));
}
