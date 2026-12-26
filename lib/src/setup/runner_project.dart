/// The one-time change to an app's `linux/`, `windows/` or `macos/` project
/// that copies the cores into the built app.
library;

import 'dart:convert';

import 'setup_command.dart';

const _begin = '# >>> v2ray_box: bundles the cores >>>';
const _end = '# <<< v2ray_box <<<';

/// The app's `CMakeLists.txt` with the install rule, for Linux and Windows.
/// Applying it again changes nothing.
String patchCMake(String text, String platform) {
  // At the end, because the Linux project empties the bundle directory first.
  final block =
      '''
$_begin
# Added by "dart run v2ray_box:setup $platform", which also fills cores/.
if(EXISTS "\${CMAKE_CURRENT_SOURCE_DIR}/cores")
  install(DIRECTORY "\${CMAKE_CURRENT_SOURCE_DIR}/cores"
    DESTINATION "\${CMAKE_INSTALL_PREFIX}"
    USE_SOURCE_PERMISSIONS
    COMPONENT Runtime
    PATTERN ".*" EXCLUDE)
else()
  message(WARNING "The app gets no VPN cores: run dart run v2ray_box:setup $platform")
endif()
$_end
''';
  final start = text.indexOf(_begin);
  final end = text.indexOf(_end);
  if (start != -1 && end != -1) {
    final rest = text.substring(end + _end.length).trimLeft();
    return '${text.substring(0, start)}$block$rest';
  }
  return '${text.trimRight()}\n\n$block';
}

const _phaseId = '7632626F7800000000000001';
const _phaseName = 'v2ray_box: bundle the cores';

/// Copies executables to `Contents/Helpers`, where code belongs, and signs
/// them like the app; data goes to `Contents/Resources`.
const _embedScript = r'''
set -e
cores="$SRCROOT/cores"
contents="$TARGET_BUILD_DIR/$CONTENTS_FOLDER_PATH"
if [ ! -d "$cores" ]; then
  echo "warning: The app gets no VPN cores: run dart run v2ray_box:setup macos"
  exit 0
fi
mkdir -p "$contents/Helpers" "$contents/Resources"
identity="${EXPANDED_CODE_SIGN_IDENTITY:--}"
# Apple's time stamp is only needed, and only asked for, to notarize.
case "${EXPANDED_CODE_SIGN_IDENTITY_NAME:-}" in
  "Developer ID"*) timestamp=--timestamp ;;
  *) timestamp=--timestamp=none ;;
esac
for core in xray sing-box; do
  [ -f "$cores/$core" ] || continue
  cp -f "$cores/$core" "$contents/Helpers/$core"
  codesign --force --options runtime $timestamp --sign "$identity" --identifier "$PRODUCT_BUNDLE_IDENTIFIER.$core" "$contents/Helpers/$core"
done
for file in "$cores"/*.dat "$cores"/LICENSE-*; do
  [ -f "$file" ] || continue
  cp -f "$file" "$contents/Resources/"
done
''';

/// The app's `project.pbxproj` with the build phase in the application
/// target. Applying it again only brings the phase up to date.
String patchXcodeProject(String text) {
  // A JSON string is also a valid string of this format.
  final phase =
      '''
\t\t$_phaseId /* $_phaseName */ = {
\t\t\tisa = PBXShellScriptBuildPhase;
\t\t\talwaysOutOfDate = 1;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
\t\t\t);
\t\t\tname = "$_phaseName";
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t\tshellPath = /bin/sh;
\t\t\tshellScript = ${jsonEncode(_embedScript)};
\t\t};
''';
  final present = RegExp(
    '\t\t$_phaseId [^\n]* = \\{\n.*?\n\t\t\\};\n',
    dotAll: true,
  ).firstMatch(text);
  if (present != null) {
    return text.replaceRange(present.start, present.end, phase);
  }

  const section = '/* Begin PBXShellScriptBuildPhase section */\n';
  final sectionStart = text.indexOf(section);
  // The application target: its product type comes after its phases.
  final target = RegExp(
    r'isa = PBXNativeTarget;(?:(?!isa = ).)*?buildPhases = \(\n'
    r'(?:(?!isa = ).)*?(\t*\);)'
    r'(?:(?!isa = ).)*?productType = "com\.apple\.product-type\.application"',
    dotAll: true,
  ).firstMatch(text);
  if (sectionStart == -1 || target == null) {
    throw const SetupException(
      'macos/Runner.xcodeproj has no application target this tool '
      'understands; create it again with "flutter create --platforms=macos ."',
    );
  }
  final listEnd = text.indexOf(
    target[1]!,
    text.indexOf('buildPhases = (', target.start),
  );
  final patched = text.replaceRange(
    listEnd,
    listEnd,
    '\t\t\t\t$_phaseId /* $_phaseName */,\n',
  );
  final at = patched.indexOf(section) + section.length;
  return patched.replaceRange(at, at, phase);
}
