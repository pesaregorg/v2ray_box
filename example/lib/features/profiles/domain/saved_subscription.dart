import '../../../core/v2ray_box_types.dart';

/// A subscription the user added, with what its provider said last time.
class SavedSubscription {
  const SavedSubscription({
    required this.id,
    required this.url,
    required this.title,
    this.updatedAt,
    this.used = 0,
    this.total,
    this.expire,
    this.webPageUrl,
  });

  factory SavedSubscription.fromJson(Map<String, dynamic> json) =>
      SavedSubscription(
        id: json['id'] as String,
        url: json['url'] as String,
        title: json['title'] as String,
        updatedAt: _date(json['updatedAt']),
        used: json['used'] as int? ?? 0,
        total: json['total'] as int?,
        expire: _date(json['expire']),
        webPageUrl: json['webPageUrl'] as String?,
      );

  final String id;
  final String url;
  final String title;
  final DateTime? updatedAt;

  /// Bytes used so far.
  final int used;

  /// Allowance in bytes; null when there is no limit.
  final int? total;

  /// End of the subscription; null when it does not end.
  final DateTime? expire;

  /// The account page of the provider.
  final String? webPageUrl;

  /// Used share of the allowance, 0 to 1; null without a limit.
  double? get usage => total == null ? null : (used / total!).clamp(0, 1);

  /// Whole days until [expire], negative once it is over; null without an end.
  int? daysLeft(DateTime now) =>
      expire == null ? null : (expire!.difference(now).inHours / 24).floor();

  /// This subscription after a download at [now].
  SavedSubscription updated(Subscription fetched, DateTime now) =>
      SavedSubscription(
        id: id,
        url: url,
        title: title,
        updatedAt: now,
        used:
            (fetched.userInfo?.upload ?? 0) + (fetched.userInfo?.download ?? 0),
        total: fetched.userInfo?.total,
        expire: fetched.userInfo?.expire,
        webPageUrl: fetched.webPageUrl,
      );

  SavedSubscription renamed(String title) => SavedSubscription(
    id: id,
    url: url,
    title: title,
    updatedAt: updatedAt,
    used: used,
    total: total,
    expire: expire,
    webPageUrl: webPageUrl,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'url': url,
    'title': title,
    'updatedAt': ?updatedAt?.toIso8601String(),
    'used': used,
    'total': ?total,
    'expire': ?expire?.toIso8601String(),
    'webPageUrl': ?webPageUrl,
  };

  static DateTime? _date(Object? text) =>
      text == null ? null : DateTime.parse(text as String);
}
