import 'dart:io';

import '../../models/core_engine.dart';
import '../../models/core_info.dart';

/// File name of the executable of [engine].
String executableName(CoreEngine engine) =>
    (engine == CoreEngine.xray ? 'xray' : 'sing-box') +
    (Platform.isWindows ? '.exe' : '');

/// Finds the executables and data files that `dart run v2ray_box:setup` put
/// into the app.
class CoreLocator {
  /// Looks in [coreDirectory] first. [executable] is the app's own.
  CoreLocator({this.coreDirectory, String? executable})
    : _appDirectory = File(executable ?? Platform.resolvedExecutable).parent;

  /// Chosen by the app; may be null.
  final String? coreDirectory;

  final Directory _appDirectory;
  final _versions = <String, String?>{};

  List<String> get _directories => [
    if (coreDirectory != null) Directory(coreDirectory!).absolute.path,
    if (Platform.isMacOS) ...[
      '${_appDirectory.parent.path}/Helpers',
      // Data files may not lie among executables in a signed bundle.
      '${_appDirectory.parent.path}/Resources',
    ] else
      '${_appDirectory.path}${Platform.pathSeparator}cores',
  ];

  /// Absolute path of the file [name], or null when the app does not have it.
  String? find(String name) => _directories
      .map((directory) => '$directory${Platform.pathSeparator}$name')
      .where((path) => File(path).existsSync())
      .firstOrNull;

  /// Absolute path of [engine], or null when the app does not have it.
  String? core(CoreEngine engine) => find(executableName(engine));

  /// Availability and version of [engine].
  Future<CoreStatus> status(CoreEngine engine) async {
    final path = core(engine);
    if (path == null) return const CoreStatus();
    if (!_versions.containsKey(path)) {
      try {
        final result = await Process.run(path, ['version']);
        // "Xray 26.12.22 (Xray, ...", "sing-box version 1.14.11"
        _versions[path] = RegExp(
          r'^(?:Xray|sing-box version) (\S+)',
        ).firstMatch('${result.stdout}')?[1];
      } on ProcessException {
        // There, but not runnable: wrong architecture or no permission.
        return const CoreStatus();
      }
    }
    return CoreStatus(available: true, version: _versions[path]);
  }
}
