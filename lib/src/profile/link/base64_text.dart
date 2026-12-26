import 'dart:convert';

/// Decodes base64 or base64url text with or without padding and line breaks.
/// Returns null when it is not base64, or not UTF-8 inside.
String? tryDecodeBase64Text(String text) {
  final compact = text
      .replaceAll(RegExp(r'[\s=]'), '')
      .replaceAll('-', '+')
      .replaceAll('_', '/');
  if (compact.isEmpty) return null;
  try {
    return utf8.decode(
      base64.decode(compact.padRight((compact.length + 3) ~/ 4 * 4, '=')),
    );
  } on FormatException {
    return null;
  }
}

/// base64url without padding, the form share links use for user info.
String encodeBase64Url(String text) =>
    base64Url.encode(utf8.encode(text)).replaceAll('=', '');
