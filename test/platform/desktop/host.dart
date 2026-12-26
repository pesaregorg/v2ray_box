import 'dart:io';

import 'package:flutter/foundation.dart';

/// The system the tests run on. Under `flutter test` the default is Android,
/// which would get configurations for Android.
final hostPlatform = switch (Platform.operatingSystem) {
  'macos' => TargetPlatform.macOS,
  'windows' => TargetPlatform.windows,
  _ => TargetPlatform.linux,
};
