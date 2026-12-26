import 'dart:convert';

import '../profile/link/base64_text.dart';
import '../profile/proxy_profile.dart';
import '../profile/singbox_outbound_parser.dart';
import '../profile/xray_outbound_parser.dart';

/// Reads every profile out of [text]: share links one per line, the same in
/// base64, a sing-box or Xray configuration, or a list of Xray configurations.
List<ProxyProfile> parseProfiles(String text) {
  final body = text.trim().replaceFirst('\uFEFF', '');
  if (body.startsWith('{') || body.startsWith('[')) {
    try {
      return _fromJson(jsonDecode(body));
    } on FormatException {
      return const [];
    }
  }
  if (!body.contains('://')) {
    final decoded = tryDecodeBase64Text(body);
    return decoded == null || decoded.trim() == body
        ? const []
        : parseProfiles(decoded);
  }
  return [
    for (final line in const LineSplitter().convert(body))
      ?ProxyProfile.tryParse(line),
  ];
}

List<ProxyProfile> _fromJson(Object? json) {
  if (json is List) {
    return [
      for (final item in json)
        ...item is String ? parseProfiles(item) : _fromJson(item),
    ];
  }
  if (json is! Map<String, dynamic>) return const [];
  final nodes = [
    for (final key in ['outbounds', 'endpoints'])
      ...?(json[key] as List?)?.whereType<Map<String, dynamic>>(),
  ];
  return nodes.any((n) => n['protocol'] is String)
      ? _fromXray(json, nodes)
      : _fromSingbox(nodes);
}

/// [node] with its chain of earlier hops, looked up by tag. A chain that
/// loops, or that leads to something which is not a proxy, ends there.
ProxyProfile? _withDetour(
  Map<String, dynamic> node,
  Map<String, Map<String, dynamic>> byTag,
  ProxyProfile? Function(Map<String, dynamic>) parse,
  String? Function(Map<String, dynamic>) detourOf, [
  Set<String> seen = const {},
]) {
  final profile = parse(node);
  final tag = detourOf(node);
  final next = byTag[tag];
  if (profile == null || next == null || seen.contains(tag)) return profile;
  return profile.copyWith(
    detour: _withDetour(next, byTag, parse, detourOf, {...seen, tag!}),
  );
}

Map<String, Map<String, dynamic>> _byTag(List<Map<String, dynamic>> nodes) => {
  for (final node in nodes)
    if (node['tag'] case final String tag) tag: node,
};

List<ProxyProfile> _fromSingbox(List<Map<String, dynamic>> nodes) {
  String? detourOf(Map<String, dynamic> n) => n['detour'] as String?;
  final byTag = _byTag(nodes);
  // An outbound that others go through is a hop, not a choice of its own.
  final hops = {for (final n in nodes) detourOf(n)};
  return [
    for (final node in nodes)
      if (!hops.contains(node['tag']))
        ?_withDetour(node, byTag, parseSingboxOutbound, detourOf),
  ];
}

List<ProxyProfile> _fromXray(
  Map<String, dynamic> json,
  List<Map<String, dynamic>> nodes,
) {
  String? detourOf(Map<String, dynamic> n) {
    final sockopt = (n['streamSettings'] as Map?)?['sockopt'] as Map?;
    return sockopt?['dialerProxy'] as String?;
  }

  final byTag = _byTag(nodes);
  final hops = {for (final n in nodes) detourOf(n)};
  final profiles = [
    for (final node in nodes)
      if (!hops.contains(node['tag']))
        ?_withDetour(node, byTag, parseXrayOutbound, detourOf),
  ];
  // Panels put one server in each configuration and its name in `remarks`.
  final remarks = json['remarks'] as String? ?? '';
  return profiles.length == 1 && remarks.isNotEmpty
      ? [profiles.single.copyWith(name: remarks)]
      : profiles;
}
