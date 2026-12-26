/// A share link split into its parts.
///
/// `Uri.parse` rejects much of what is found in the wild (raw base64 user
/// info, port lists, unescaped names), so the split is done by hand.
class LinkUri {
  LinkUri._(
    this.scheme,
    this.rawUserInfo,
    this.host,
    this.portText,
    this.path,
    this._query,
    this.name,
  );

  /// Lower-case scheme.
  final String scheme;

  /// Text before `@`, still percent-encoded; null when there is no `@`.
  final String? rawUserInfo;

  /// Host without brackets.
  final String host;

  /// Port as written; may be empty or a port list.
  final String portText;

  /// Path between the authority and the query.
  final String path;

  /// Decoded fragment.
  final String name;

  final Map<String, String> _query;

  /// Splits [link]. Throws [FormatException] when there is no scheme.
  factory LinkUri.parse(String link) {
    final text = link.trim().replaceAll('&amp;', '&');
    final schemeEnd = text.indexOf('://');
    if (schemeEnd <= 0) throw const FormatException('Not a share link');
    var rest = text.substring(schemeEnd + 3);

    String cut(String separator) {
      final i = rest.indexOf(separator);
      if (i < 0) return '';
      final tail = rest.substring(i + 1);
      rest = rest.substring(0, i);
      return tail;
    }

    final fragment = cut('#');
    final query = cut('?');
    final at = rest.lastIndexOf('@');
    final userInfo = at < 0 ? null : rest.substring(0, at);
    rest = rest.substring(at + 1);
    final path = cut('/');

    var host = rest;
    var port = '';
    final bracket = rest.startsWith('[') ? rest.indexOf(']') : -1;
    if (bracket > 0) {
      host = rest.substring(1, bracket);
      if (rest.startsWith(':', bracket + 1)) port = rest.substring(bracket + 2);
    } else {
      // An IPv6 address without brackets still ends in `:port`.
      final colon = rest.lastIndexOf(':');
      if (colon >= 0) {
        host = rest.substring(0, colon);
        port = rest.substring(colon + 1);
      }
    }

    return LinkUri._(
      text.substring(0, schemeEnd).toLowerCase(),
      userInfo,
      decodeText(host),
      port.trim(),
      path,
      {
        for (final pair in query.split('&'))
          if (pair.contains('='))
            _normalizeKey(pair.substring(0, pair.indexOf('='))): decodeText(
              pair.substring(pair.indexOf('=') + 1),
            ),
      },
      decodeText(fragment).trim(),
    );
  }

  static String _normalizeKey(String key) =>
      decodeText(key).toLowerCase().replaceAll(RegExp('[-_]'), '');

  /// The first non-empty query value among [keys]. Case, `-` and `_` in the
  /// name do not matter: links in the wild disagree on all three.
  String? operator [](String keys) {
    for (final key in keys.split('|')) {
      final value = _query[_normalizeKey(key)];
      if (value != null && value.isNotEmpty) return value;
    }
    return null;
  }

  /// Whether any of [keys] holds a true value (`1` or `true`).
  bool flag(String keys) => keys
      .split('|')
      .any((key) => const {'1', 'true'}.contains(this[key]?.toLowerCase()));

  /// Decoded user info.
  String get userInfo => decodeText(rawUserInfo ?? '');

  /// User info split at the first `:` before decoding, so that an escaped
  /// colon stays inside its half.
  (String, String) get userAndPassword {
    final raw = rawUserInfo ?? '';
    final colon = raw.indexOf(':');
    return colon < 0
        ? (decodeText(raw), '')
        : (
            decodeText(raw.substring(0, colon)),
            decodeText(raw.substring(colon + 1)),
          );
  }

  /// The port, or [fallback] when the link has none. Throws
  /// [FormatException] when it is out of range or missing.
  int port([int? fallback]) {
    final value = portText.isEmpty ? fallback : int.tryParse(portText);
    if (value == null || value < 1 || value > 65535) {
      throw const FormatException('Missing or invalid port');
    }
    return value;
  }

  /// Percent-decodes [text]; malformed escapes leave it as it is.
  static String decodeText(String text) {
    if (!text.contains('%')) return text;
    try {
      return Uri.decodeComponent(text);
    } on ArgumentError {
      return text;
    } on FormatException {
      return text;
    }
  }
}
