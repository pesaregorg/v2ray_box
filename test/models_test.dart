import 'package:flutter_test/flutter_test.dart';
import 'package:v2ray_box/v2ray_box.dart';

void main() {
  group('VpnStatus', () {
    test('fromString parses all values', () {
      expect(VpnStatus.fromString('stopped'), VpnStatus.stopped);
      expect(VpnStatus.fromString('starting'), VpnStatus.starting);
      expect(VpnStatus.fromString('started'), VpnStatus.started);
      expect(VpnStatus.fromString('stopping'), VpnStatus.stopping);
    });

    test('fromString is case-insensitive', () {
      expect(VpnStatus.fromString('STOPPED'), VpnStatus.stopped);
      expect(VpnStatus.fromString('Started'), VpnStatus.started);
    });

    test('fromString defaults to stopped for unknown', () {
      expect(VpnStatus.fromString('unknown'), VpnStatus.stopped);
      expect(VpnStatus.fromString(null), VpnStatus.stopped);
      expect(VpnStatus.fromString(''), VpnStatus.stopped);
    });
  });

  group('VpnMode', () {
    test('fromString parses all values', () {
      expect(VpnMode.fromString('vpn'), VpnMode.vpn);
      expect(VpnMode.fromString('proxy'), VpnMode.proxy);
    });

    test('fromString defaults to vpn for unknown', () {
      expect(VpnMode.fromString('unknown'), VpnMode.vpn);
      expect(VpnMode.fromString(null), VpnMode.vpn);
    });

    test('value returns name', () {
      expect(VpnMode.vpn.value, 'vpn');
      expect(VpnMode.proxy.value, 'proxy');
    });
  });

  group('PerAppProxyMode', () {
    test('fromString parses all values', () {
      expect(PerAppProxyMode.fromString('off'), PerAppProxyMode.off);
      expect(PerAppProxyMode.fromString('include'), PerAppProxyMode.include);
      expect(PerAppProxyMode.fromString('exclude'), PerAppProxyMode.exclude);
    });

    test('fromString defaults to off for unknown', () {
      expect(PerAppProxyMode.fromString('unknown'), PerAppProxyMode.off);
      expect(PerAppProxyMode.fromString(null), PerAppProxyMode.off);
    });

    test('value returns name', () {
      expect(PerAppProxyMode.off.value, 'off');
      expect(PerAppProxyMode.include.value, 'include');
      expect(PerAppProxyMode.exclude.value, 'exclude');
    });
  });

  group('VpnStats', () {
    test('default constructor has zero values', () {
      const stats = VpnStats();
      expect(stats.uplink, 0);
      expect(stats.downlink, 0);
      expect(stats.uplinkTotal, 0);
      expect(stats.downlinkTotal, 0);
      expect(stats.connectionsIn, 0);
      expect(stats.connectionsOut, 0);
    });

    test('fromJson parses correctly', () {
      final stats = VpnStats.fromJson({
        'connections-in': 5,
        'connections-out': 10,
        'uplink': 1024,
        'downlink': 2048,
        'uplink-total': 100000,
        'downlink-total': 500000,
      });
      expect(stats.connectionsIn, 5);
      expect(stats.connectionsOut, 10);
      expect(stats.uplink, 1024);
      expect(stats.downlink, 2048);
      expect(stats.uplinkTotal, 100000);
      expect(stats.downlinkTotal, 500000);
    });

    test('fromJson handles missing values', () {
      final stats = VpnStats.fromJson({});
      expect(stats.uplink, 0);
      expect(stats.downlink, 0);
    });

    test('fromJson handles null values', () {
      final stats = VpnStats.fromJson({'uplink': null, 'downlink': null});
      expect(stats.uplink, 0);
      expect(stats.downlink, 0);
    });

    test('formatBytes formats correctly', () {
      expect(VpnStats.formatBytes(0), '0 B');
      expect(VpnStats.formatBytes(512), '512 B');
      expect(VpnStats.formatBytes(1024), '1.0 KB');
      expect(VpnStats.formatBytes(1536), '1.5 KB');
      expect(VpnStats.formatBytes(1048576), '1.0 MB');
      expect(VpnStats.formatBytes(1073741824), '1.00 GB');
    });

    test('formattedUplink appends /s', () {
      const stats = VpnStats(uplink: 1024);
      expect(stats.formattedUplink, '1.0 KB/s');
    });

    test('formattedDownlink appends /s', () {
      const stats = VpnStats(downlink: 2048);
      expect(stats.formattedDownlink, '2.0 KB/s');
    });

    test('formattedUplinkTotal does not append /s', () {
      const stats = VpnStats(uplinkTotal: 1048576);
      expect(stats.formattedUplinkTotal, '1.0 MB');
    });

    test('toString contains formatted values', () {
      const stats = VpnStats(uplink: 1024, downlink: 2048);
      final str = stats.toString();
      expect(str.contains('1.0 KB/s'), isTrue);
      expect(str.contains('2.0 KB/s'), isTrue);
    });
  });

  group('TotalTraffic', () {
    test('default constructor has zero values', () {
      const traffic = TotalTraffic();
      expect(traffic.upload, 0);
      expect(traffic.download, 0);
      expect(traffic.total, 0);
    });

    test('total is sum of upload and download', () {
      const traffic = TotalTraffic(upload: 100, download: 200);
      expect(traffic.total, 300);
    });

    test('fromJson parses correctly', () {
      final traffic = TotalTraffic.fromJson({
        'upload': 5000,
        'download': 10000,
      });
      expect(traffic.upload, 5000);
      expect(traffic.download, 10000);
    });

    test('fromJson handles missing values', () {
      final traffic = TotalTraffic.fromJson({});
      expect(traffic.upload, 0);
      expect(traffic.download, 0);
    });

    test('formatBytes formats correctly', () {
      expect(TotalTraffic.formatBytes(0), '0 B');
      expect(TotalTraffic.formatBytes(1024), '1.0 KB');
      expect(TotalTraffic.formatBytes(1048576), '1.0 MB');
      expect(TotalTraffic.formatBytes(1073741824), '1.00 GB');
    });

    test('formatted getters return human-readable strings', () {
      const traffic = TotalTraffic(upload: 1048576, download: 2097152);
      expect(traffic.formattedUpload, '1.0 MB');
      expect(traffic.formattedDownload, '2.0 MB');
      expect(traffic.formattedTotal, '3.0 MB');
    });

    test('toString contains formatted values', () {
      const traffic = TotalTraffic(upload: 1024, download: 2048);
      final str = traffic.toString();
      expect(str.contains('1.0 KB'), isTrue);
      expect(str.contains('2.0 KB'), isTrue);
    });
  });

  group('AppInfo', () {
    test('fromJson parses correctly', () {
      final app = AppInfo.fromJson({
        'package-name': 'com.example.app',
        'name': 'Example App',
        'is-system-app': false,
      });
      expect(app.packageName, 'com.example.app');
      expect(app.name, 'Example App');
      expect(app.isSystemApp, isFalse);
    });

    test('fromJson defaults isSystemApp to false', () {
      final app = AppInfo.fromJson({
        'package-name': 'com.test',
        'name': 'Test',
      });
      expect(app.isSystemApp, isFalse);
    });

    test('toJson produces correct keys', () {
      final app = AppInfo(
        packageName: 'com.test',
        name: 'Test',
        isSystemApp: true,
      );
      final json = app.toJson();
      expect(json['package-name'], 'com.test');
      expect(json['name'], 'Test');
      expect(json['is-system-app'], isTrue);
    });

    test('toString contains package name', () {
      final app = AppInfo(
        packageName: 'com.test',
        name: 'Test',
        isSystemApp: false,
      );
      expect(app.toString().contains('com.test'), isTrue);
    });
  });
}
