import 'package:flutter_test/flutter_test.dart';
import 'package:v2ray_box_example/core/error_text.dart';
import 'package:v2ray_box_example/core/format.dart';
import 'package:v2ray_box_example/core/v2ray_box_types.dart';
import 'package:v2ray_box_example/features/settings/domain/app_settings.dart';
import 'package:v2ray_box_example/features/settings/domain/setting_rules.dart';
import 'package:v2ray_box_example/features/tools/domain/log_line.dart';

void main() {
  test('log levels of both cores', () {
    LogLevel level(String line) => LogLine.parse(line).level;
    expect(level('2026/12/26 08:00:00.1 [Warning] core: x'), LogLevel.warning);
    expect(level('2026/12/26 08:00:00.1 [Info] [1] proxy: x'), LogLevel.info);
    expect(
      level('\x1B[31mERROR\x1B[0m[0003] connection: error'),
      LogLevel.error,
    );
    expect(level('+0330 2026-12-26 08:00:00 WARN [1 0ms] x'), LogLevel.warning);
    expect(level('2026/12/26 from 1.1.1.1 accepted tcp:x'), LogLevel.info);
    expect(LogLine.parse('\x1B[36mINFO\x1B[0m x').text, 'INFO x');
  });

  test('typed values are checked', () {
    expect(SettingRules.port('2080'), null);
    expect(SettingRules.port('0'), null);
    expect(SettingRules.port('80'), isNotNull);
    expect(SettingRules.port('x'), isNotNull);
    expect(SettingRules.range('10-20'), null);
    expect(SettingRules.range('20-10'), isNotNull);
    expect(SettingRules.range('a'), isNotNull);
    expect(SettingRules.dns('8.8.8.8'), null);
    expect(SettingRules.dns('https://dns.example/dns-query'), null);
    expect(
      SettingRules.dns('https://dns.example/dns-query', ipOnly: true),
      isNotNull,
    );
    expect(SettingRules.dns('dns.example'), isNotNull);
    expect(SettingRules.dns('ftp://8.8.8.8'), isNotNull);
    expect(SettingRules.httpsUrl('http://example.com'), isNotNull);
  });

  test('the per-app lists are separate', () {
    var s = const PerAppSettings().withMode(PerAppProxyMode.include);
    s = s.toggled('a').toggled('b').toggled('a');
    expect(s.packages, {'b'});
    s = s.withMode(PerAppProxyMode.exclude).toggled('c');
    expect(s.packages, {'c'});
    expect(s.withMode(PerAppProxyMode.include).packages, {'b'});
    expect(s.withMode(PerAppProxyMode.off).packages, isEmpty);
  });

  test('texts', () {
    expect(formatDuration(const Duration(seconds: 65)), '01:05');
    expect(formatDuration(const Duration(hours: 2, seconds: 5)), '2:00:05');
    final now = DateTime(2026, 1, 2);
    expect(formatAgo(now.subtract(const Duration(hours: 3)), now), '3 h ago');
    expect(
      describeError(
        const V2rayBoxException(V2rayBoxErrorCode.coreMissing, 'xray'),
      ),
      contains('not bundled'),
    );
    expect(
      describeAlert(const VpnAlert(type: VpnAlertType.revoked)),
      contains('Another VPN'),
    );
  });
}
