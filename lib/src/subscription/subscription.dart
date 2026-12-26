import 'dart:convert';

import '../net/http_fetch.dart';
import '../profile/json_values.dart';
import '../profile/link/base64_text.dart';
import '../profile/proxy_profile.dart';
import 'profile_list_parser.dart';

/// Traffic and expiry of a subscription (`subscription-userinfo`).
class SubscriptionUserInfo {
  /// Creates user info; every value is optional in practice.
  const SubscriptionUserInfo({
    this.upload = 0,
    this.download = 0,
    this.total,
    this.expire,
  });

  /// Uploaded bytes.
  final int upload;

  /// Downloaded bytes.
  final int download;

  /// Traffic allowance in bytes; null when unlimited or unknown.
  final int? total;

  /// End of the subscription; null when it does not end or is unknown.
  final DateTime? expire;

  /// Bytes left of [total], never negative; null when there is no limit.
  int? get remaining =>
      total == null ? null : (total! - upload - download).clamp(0, total!);

  /// Parses `upload=1; download=2; total=3; expire=1700000000`.
  static SubscriptionUserInfo? tryParse(String? header) {
    if (header == null) return null;
    final values = {
      for (final part in header.split(RegExp('[;,]')))
        if (part.split('=') case [final key, final value])
          key.trim().toLowerCase(): num.tryParse(value.trim())?.toInt(),
    };
    if (values.values.nonNulls.isEmpty) return null;
    // Panels write 0 for "no limit".
    int? positive(String key) => (values[key] ?? 0) > 0 ? values[key] : null;
    final expire = positive('expire');
    return SubscriptionUserInfo(
      upload: values['upload'] ?? 0,
      download: values['download'] ?? 0,
      total: positive('total'),
      expire: expire == null || expire > 8640000000000
          ? null
          : DateTime.fromMillisecondsSinceEpoch(expire * 1000, isUtc: true),
    );
  }
}

/// A downloaded list of servers with what its provider says about it.
class Subscription {
  /// Creates a subscription.
  const Subscription({
    required this.profiles,
    this.title,
    this.updateInterval,
    this.userInfo,
    this.supportUrl,
    this.webPageUrl,
  });

  /// The usable entries, in order. Broken ones are left out.
  final List<ProxyProfile> profiles;

  /// Name given by the provider.
  final String? title;

  /// How often the provider wants the list to be refreshed.
  final Duration? updateInterval;

  /// Traffic and expiry.
  final SubscriptionUserInfo? userInfo;

  /// Where to ask for help.
  final String? supportUrl;

  /// The account page.
  final String? webPageUrl;

  /// Reads a downloaded [body] and its response [headers] (lower-case names).
  /// `#profile-title: ...` lines at the top of the body count as headers too.
  factory Subscription.parse(
    String body, {
    Map<String, String> headers = const {},
  }) {
    final text = body.contains('://') ? body : tryDecodeBase64Text(body) ?? '';
    final comments = {
      for (final m in RegExp(
        r'^(?:#|//)\s*([a-z-]+):\s*(.+?)\s*$',
        multiLine: true,
        caseSensitive: false,
      ).allMatches(text))
        m[1]!.toLowerCase(): m[2]!,
    };
    String? header(String name) =>
        nullIfEmpty((headers[name] ?? comments[name] ?? '').trim());
    final hours = double.tryParse(header('profile-update-interval') ?? '');
    return Subscription(
      profiles: parseProfiles(body),
      title:
          _title(header('profile-title')) ??
          _fileName(header('content-disposition')),
      updateInterval: hours == null || hours <= 0
          ? null
          : Duration(minutes: (hours * 60).round()),
      userInfo: SubscriptionUserInfo.tryParse(header('subscription-userinfo')),
      supportUrl: header('support-url'),
      webPageUrl: header('profile-web-page-url'),
    );
  }

  static String? _title(String? header) {
    if (header == null || !header.startsWith('base64:')) return header;
    return tryDecodeBase64Text(header.substring(7));
  }

  static String? _fileName(String? disposition) {
    final match = RegExp(
      r'''filename\*?=(?:UTF-8'')?"?([^";]+)''',
      caseSensitive: false,
    ).firstMatch(disposition ?? '');
    if (match == null) return null;
    try {
      return Uri.decodeComponent(match[1]!);
    } on ArgumentError {
      return match[1];
    }
  }
}

/// Downloads and reads the subscription at [url].
Future<Subscription> downloadSubscription(
  String url, {
  required String userAgent,
  required Duration timeout,
  String? proxy,
}) async {
  final (body, headers) = await httpFetch(
    Uri.tryParse(url.trim()) ?? Uri(),
    userAgent: userAgent,
    timeout: timeout,
    maxBytes: 16 << 20,
    proxy: proxy,
  );
  return Subscription.parse(
    utf8.decode(body, allowMalformed: true),
    headers: headers,
  );
}
