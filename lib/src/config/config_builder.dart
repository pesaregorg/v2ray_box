import 'dart:convert';

import '../models/core_engine.dart';
import 'connection_spec.dart';
import 'singbox_config.dart';
import 'xray_config.dart';

/// The configuration text for the core that [spec] selects.
String buildConfigText(ConnectionSpec spec) => jsonEncode(
  spec.engine == CoreEngine.xray
      ? buildXrayConfig(spec)
      : buildSingboxConfig(spec),
);
