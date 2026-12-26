import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../models/core_engine.dart';
import '../profile/proxy_profile.dart';
import 'config_common.dart';
import 'config_options.dart';
import 'singbox_config.dart';
import 'singbox_outbound.dart';
import 'xray_config.dart';
import 'xray_outbound.dart';

/// Configuration of an auxiliary core that opens one HTTP proxy port per
/// profile: `ports[i]` leads through `profiles[i]`.
String buildTestConfig(
  CoreEngine engine,
  List<ProxyProfile> profiles,
  List<int> ports,
  ConfigOptions options, {
  String dataDirectory = '',
}) => jsonEncode(
  engine == CoreEngine.xray
      ? _xray(profiles, ports, options, dataDirectory)
      : _singbox(profiles, ports, options),
);

Map<String, dynamic> _xray(
  List<ProxyProfile> profiles,
  List<int> ports,
  ConfigOptions options,
  String dataDirectory,
) {
  final names = {for (final p in profiles) ...serverNames(p)};
  return {
    if (dataDirectory.isNotEmpty) 'env': {'xray.location.asset': dataDirectory},
    'log': xrayLog(LogLevel.error),
    'inbounds': [
      for (final (i, port) in ports.indexed)
        {
          'tag': 'test-in-$i',
          'protocol': 'http',
          'listen': '127.0.0.1',
          'port': port,
        },
    ],
    'outbounds': [
      for (final (i, p) in profiles.indexed)
        ...buildXrayOutbounds(p, 'test-out-$i', options),
      {'tag': 'direct', 'protocol': 'freedom'},
    ],
    if (names.isNotEmpty) 'dns': xrayDirectDns(options),
    'routing': {
      'rules': [
        {
          'inboundTag': [dnsDirectTag],
          'outboundTag': 'direct',
        },
        for (final i in Iterable<int>.generate(profiles.length))
          {
            'inboundTag': ['test-in-$i'],
            'outboundTag': 'test-out-$i',
          },
      ],
    },
  };
}

Map<String, dynamic> _singbox(
  List<ProxyProfile> profiles,
  List<int> ports,
  ConfigOptions options,
) {
  final nodes = SingboxOutbounds();
  for (final (i, p) in profiles.indexed) {
    nodes.add(p, 'test-out-$i', options);
  }
  return {
    'log': singboxLog(LogLevel.error),
    'dns': {
      'servers': [singboxDirectDns(options)],
    },
    'inbounds': [
      for (final (i, port) in ports.indexed)
        {
          'type': 'http',
          'tag': 'test-in-$i',
          'listen': '127.0.0.1',
          'listen_port': port,
        },
    ],
    if (nodes.endpoints.isNotEmpty) 'endpoints': nodes.endpoints,
    'outbounds': [
      ...nodes.outbounds,
      {'type': 'direct', 'tag': 'direct'},
    ],
    'route': {
      'rules': [
        for (final i in Iterable<int>.generate(profiles.length))
          {
            'inbound': 'test-in-$i',
            'action': 'route',
            'outbound': 'test-out-$i',
          },
      ],
      'default_domain_resolver': singboxResolver(options),
      // Measures past a running tunnel. Not on Android: the app is outside
      // its own tunnel there, and a child process may not watch the routes.
      if (defaultTargetPlatform != TargetPlatform.android)
        'auto_detect_interface': true,
    },
  };
}
