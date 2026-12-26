import 'dart:io';

import 'package:v2ray_box/src/setup/setup_command.dart';

/// `dart run v2ray_box:setup <platform>`, in the directory of an app.
Future<void> main(List<String> arguments) async {
  try {
    await runSetup(arguments, app: Directory.current);
  } on SetupException catch (e) {
    stderr.writeln('v2ray_box setup: ${e.message}');
    exitCode = 1;
  }
}
