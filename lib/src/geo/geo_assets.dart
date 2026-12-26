import 'dart:convert';
import 'dart:io';

import '../models/v2ray_box_exception.dart';
import '../net/http_fetch.dart';
import '../platform/v2ray_box_platform.dart';

/// State of one geo data file on this device.
class GeoAssetStatus {
  /// Creates a status.
  const GeoAssetStatus({
    required this.name,
    required this.sourceUrl,
    this.size,
    this.updatedAt,
  });

  /// File name, `geoip.dat` or `geosite.dat`.
  final String name;

  /// Where [GeoAssets.update] downloads it from.
  final String sourceUrl;

  /// Size in bytes; null when the file is missing.
  final int? size;

  /// Time of the last download; null when the file is missing.
  final DateTime? updatedAt;

  /// Whether the file is there.
  bool get isInstalled => size != null;
}

/// The `geoip.dat` and `geosite.dat` files that Xray needs for region presets,
/// ad blocking, and `geoip:` / `geosite:` rules.
///
/// sing-box does not use them: it downloads the rule sets it needs by itself.
class GeoAssets {
  /// Used by `V2rayBox.geoAssets`. [proxy] returns the `findProxy` value of
  /// the running connection, or null.
  GeoAssets(this._platform, {required Future<String?> Function() proxy})
    : _proxy = proxy;

  final V2rayBoxPlatform _platform;
  final Future<String?> Function() _proxy;

  static const _settingKey = 'geo_sources';

  /// Default download addresses.
  static const defaultSources = {
    'geoip.dat':
        'https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geoip.dat',
    'geosite.dat':
        'https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geosite.dat',
  };

  /// The download addresses in use.
  Future<Map<String, String>> getSources() async {
    final saved = await _platform.readSetting(_settingKey);
    return {
      ...defaultSources,
      if (saved != null) ...(jsonDecode(saved) as Map).cast<String, String>(),
    };
  }

  /// Changes download addresses; files not named keep theirs. Null goes back
  /// to [defaultSources].
  Future<void> setSources(Map<String, String>? sources) async {
    for (final name in (sources ?? const {}).keys) {
      if (!defaultSources.containsKey(name)) {
        throw ArgumentError.value(name, 'sources', 'unknown geo file');
      }
    }
    await _platform.writeSetting(
      _settingKey,
      sources == null ? null : jsonEncode({...await getSources(), ...sources}),
    );
  }

  /// What is installed.
  Future<List<GeoAssetStatus>> status() async {
    final directory = await _platform.getDataDirectory();
    return [
      for (final MapEntry(:key, :value) in (await getSources()).entries)
        await () async {
          final stat = await File('$directory/$key').stat();
          final found = stat.type == FileSystemEntityType.file;
          return GeoAssetStatus(
            name: key,
            sourceUrl: value,
            size: found ? stat.size : null,
            updatedAt: found ? stat.modified : null,
          );
        }(),
    ];
  }

  /// Whether both files are there.
  Future<bool> isInstalled() async =>
      (await status()).every((asset) => asset.isInstalled);

  /// Downloads both files, replacing the old ones only after a complete
  /// download. Goes through the running connection when [throughProxy] is
  /// true and there is one. A running core reads the new files after a
  /// restart.
  Future<void> update({
    bool throughProxy = true,
    Duration timeout = const Duration(minutes: 3),
  }) async {
    final directory = await _platform.getDataDirectory();
    final proxy = throughProxy ? await _proxy() : null;
    for (final MapEntry(:key, :value) in (await getSources()).entries) {
      final (bytes, _) = await httpFetch(
        Uri.tryParse(value) ?? Uri(),
        userAgent: 'v2ray_box',
        timeout: timeout,
        maxBytes: 128 << 20,
        proxy: proxy,
      );
      // Both files are protobuf messages whose first field is a list, so they
      // start with 0x0a. An error page does not.
      if (bytes.isEmpty || bytes.first != 0x0a) {
        throw V2rayBoxException(
          networkErrorCode,
          '$key is not a geo data file',
        );
      }
      final part = File('$directory/$key.part');
      await part.parent.create(recursive: true);
      await part.writeAsBytes(bytes, flush: true);
      await part.rename('$directory/$key');
    }
  }
}
