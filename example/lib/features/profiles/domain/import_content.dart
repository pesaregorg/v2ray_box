import 'dart:convert';

import '../../../core/v2ray_box_types.dart';

/// What a pasted or scanned text turned out to be.
sealed class ImportContent {
  const ImportContent();
}

/// Servers, from share links or a list in any subscription format.
final class ImportedServers extends ImportContent {
  const ImportedServers(this.servers);

  final List<ProxyProfile> servers;
}

/// The address of a subscription.
final class ImportedSubscription extends ImportContent {
  const ImportedSubscription(this.url);

  final String url;
}

/// A complete core configuration.
final class ImportedConfig extends ImportContent {
  const ImportedConfig(this.name, this.config);

  final String name;
  final String config;
}

/// Finds out what [text] is. Throws [FormatException] with a message for the
/// user when it is nothing the app can add.
ImportContent parseImport(String text) {
  final input = text.trim();
  if (input.isEmpty) throw const FormatException('There is no text to add.');

  if (input.startsWith('{')) return _config(input);

  final uri = Uri.tryParse(input);
  // An HTTP proxy link looks like a web address too, but names a user or
  // nothing after the port.
  if (uri != null &&
      (uri.scheme == 'http' || uri.scheme == 'https') &&
      uri.host.isNotEmpty &&
      uri.userInfo.isEmpty &&
      (uri.path.length > 1 || uri.hasQuery)) {
    return ImportedSubscription(input);
  }

  final servers = ProxyProfile.parseAll(input);
  if (servers.isNotEmpty) return ImportedServers(servers);
  if (!input.contains('\n') && input.contains('://')) {
    // Parse once more for the reason.
    ProxyProfile.parse(input);
  }
  throw const FormatException(
    'This is not a share link, a subscription address or a core configuration.',
  );
}

ImportedConfig _config(String input) {
  final Object? json;
  try {
    json = jsonDecode(input);
  } on FormatException catch (e) {
    throw FormatException('This JSON has an error: ${e.message}');
  }
  if (json case {'outbounds': [_, ...]}) {
    final name = json['remarks'];
    return ImportedConfig(
      name is String && name.isNotEmpty ? name : 'Custom configuration',
      const JsonEncoder.withIndent('  ').convert(json),
    );
  }
  throw const FormatException(
    'This JSON has no outbounds, so it is not a core configuration.',
  );
}
