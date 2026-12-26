import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:v2ray_box/src/setup/core_release.dart';
import 'package:v2ray_box/src/setup/runner_project.dart';
import 'package:v2ray_box/src/setup/setup_command.dart';

const _project = '''
/* Begin PBXNativeTarget section */
		331C80D4294CF70F00263BE5 /* RunnerTests */ = {
			isa = PBXNativeTarget;
			buildPhases = (
				331C80D1294CF70F00263BE5 /* Sources */,
			);
			productType = "com.apple.product-type.bundle.unit-test";
		};
		33CC10EC2044A3C60003C045 /* Runner */ = {
			isa = PBXNativeTarget;
			buildPhases = (
				33CC10E92044A3C60003C045 /* Sources */,
				3399D490228B24CF009A79C7 /* ShellScript */,
			);
			buildRules = (
			);
			productType = "com.apple.product-type.application";
		};
/* End PBXNativeTarget section */

/* Begin PBXShellScriptBuildPhase section */
		3399D490228B24CF009A79C7 /* ShellScript */ = {
			isa = PBXShellScriptBuildPhase;
		};
/* End PBXShellScriptBuildPhase section */
''';

void main() {
  test('CMake: once, at the end, and up to date', () {
    const before = 'project(app)\ninstall(CODE "clean")\n';
    final once = patchCMake(before, 'linux');
    expect(once, startsWith(before));
    expect(once, contains('/cores"'));
    expect(patchCMake(once, 'linux'), once);
    final old = once.replaceFirst('USE_SOURCE_PERMISSIONS', 'OLD');
    expect(patchCMake('$old# more\n', 'linux'), '$once# more\n');
  });

  test('Xcode: a phase in the application target only', () {
    final once = patchXcodeProject(_project);
    expect(
      once,
      contains(
        '3399D490228B24CF009A79C7 /* ShellScript */,\n'
        '\t\t\t\t7632626F7800000000000001 /* v2ray_box: bundle the cores */,\n'
        '\t\t\t);\n\t\t\tbuildRules',
      ),
    );
    expect('7632626F7800000000000001'.allMatches(once), hasLength(2));
    expect(patchXcodeProject(once), once);
    final old = once.replaceFirst('set -e', 'set -x');
    expect(patchXcodeProject(old), once);
    expect(
      () => patchXcodeProject('// !\$*UTF8*\$!\n'),
      throwsA(isA<SetupException>()),
    );
  });

  test('every desktop target has both cores, from the pinned releases', () {
    expect(coreReleases, hasLength(6));
    final all = coreReleases.values.expand((releases) => releases).toList();
    expect(all.map((r) => r.sha256).toSet(), hasLength(12));
    for (final release in all) {
      expect(release.sha256, matches(RegExp(r'^[0-9a-f]{64}$')));
      expect(release.url, startsWith('https://github.com/'));
    }
    for (final releases in coreReleases.values) {
      expect(releases.map((r) => r.core), ['xray', 'sing-box']);
    }
  });

  group('command', () {
    late Directory app;
    setUp(() async {
      app = await Directory.systemTemp.createTemp('v2ray_box setup');
      await File('${app.path}/pubspec.yaml').create();
      await Directory('${app.path}/linux').create();
    });
    tearDown(() => app.delete(recursive: true));

    for (final (arguments, message) in [
      (['beos'], 'Unknown platform'),
      (['windows'], 'no windows directory'),
      (['linux', '--arch', 'mips'], 'Unknown processor'),
      (['linux', '--arch', 'universal'], 'Unknown processor'),
      (['linux', '--arch'], 'needs a value'),
      (['linux', '--core', 'other'], 'Unknown core'),
      (['linux', 'macos'], 'Unknown arguments'),
      (['linux'], 'CMakeLists.txt is missing'),
    ]) {
      test(arguments.join(' '), () async {
        await expectLater(
          runSetup(arguments, app: app),
          throwsA(
            isA<SetupException>().having(
              (e) => e.message,
              'message',
              contains(message),
            ),
          ),
        );
      });
    }

    test('checksum', () async {
      final file = File('${app.path}/a file');
      await file.writeAsString('abc');
      expect(
        await sha256Of(file),
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      );
    });
  });
}
