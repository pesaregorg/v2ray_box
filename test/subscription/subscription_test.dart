import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:v2ray_box/v2ray_box.dart';

import '../fake_platform.dart';

void main() {
  final box = V2rayBox.forPlatform(FakePlatform());

  test('downloads the list and reads the headers', () async {
    String? agent;
    final server = await serve((request) {
      agent = request.headers.value('user-agent');
      request.response.headers
        ..set(
          'Subscription-Userinfo',
          'upload=1; download=2; total=10; expire=1700000000',
        )
        ..set('Profile-Title', 'base64:${base64.encode(utf8.encode('نام'))}')
        ..set('Profile-Update-Interval', '12')
        ..set('Support-Url', 'https://t.me/x')
        ..set('Profile-Web-Page-Url', 'https://x.test');
      request.response.write(
        base64.encode(utf8.encode('trojan://p@a.com:443#one')),
      );
    });
    final s = await box.fetchSubscription(
      'http://127.0.0.1:${server.port}/sub',
    );
    await server.close();
    expect(agent, 'v2ray_box/2.0');
    expect(s.profiles.single.name, 'one');
    expect(s.title, 'نام');
    expect(s.updateInterval, const Duration(hours: 12));
    expect(s.userInfo!.remaining, 7);
    expect(s.userInfo!.expire, DateTime.utc(2023, 11, 14, 22, 13, 20));
    expect(s.supportUrl, 'https://t.me/x');
    expect(s.webPageUrl, 'https://x.test');
  });

  test('failures carry the reason but not the address', () async {
    final server = await serve((r) => r.response.statusCode = 404);
    for (final (url, text) in [
      ('http://127.0.0.1:${server.port}/hidden-token', '404'),
      ('http://127.0.0.1:1/hidden-token', 'connect'),
      ('file:///hidden-token', 'http'),
      ('::hidden-token', 'http'),
    ]) {
      await expectLater(
        box.fetchSubscription(url),
        throwsA(
          isA<V2rayBoxException>()
              .having((e) => e.code, 'code', V2rayBoxErrorCode.network)
              .having((e) => '$e', 'text', contains(text))
              .having((e) => '$e', 'text', isNot(contains('hidden-token'))),
        ),
        reason: url,
      );
    }
    await server.close();
  });

  test('a server that never answers ends at the timeout', () async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    await expectLater(
      box.fetchSubscription(
        'http://127.0.0.1:${server.port}/',
        timeout: const Duration(milliseconds: 300),
      ),
      throwsA(isA<V2rayBoxException>()),
    );
    await server.close();
  });

  test('tolerates odd headers', () {
    expect(SubscriptionUserInfo.tryParse('x'), isNull);
    expect(SubscriptionUserInfo.tryParse(null), isNull);
    final unlimited = SubscriptionUserInfo.tryParse(
      'upload=1.5e3;download=;total=0;expire=0',
    )!;
    expect(unlimited.upload, 1500);
    expect(unlimited.total, isNull);
    expect(unlimited.remaining, isNull);
    expect(unlimited.expire, isNull);
    final over = SubscriptionUserInfo.tryParse('upload=9,download=9,total=10')!;
    expect(over.remaining, 0);
    expect(
      Subscription.parse(
        '',
        headers: {
          'profile-update-interval': 'soon',
          'content-disposition': 'attachment; filename*=UTF-8\'\'my%20list',
        },
      ).title,
      'my list',
    );
  });

  test('comment lines in the body count as headers', () {
    final s = Subscription.parse(
      '#profile-title: Name\n//support-url: https://s.test\n'
      'trojan://p@a.com:443#one',
    );
    expect((s.title, s.supportUrl), ('Name', 'https://s.test'));
    expect(s.profiles, hasLength(1));
  });
}
