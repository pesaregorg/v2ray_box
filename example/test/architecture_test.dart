import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Keeps the layers apart: see the structure section of the README.
void main() {
  final files = {
    for (final f in Directory('lib').listSync(recursive: true))
      if (f is File && f.path.endsWith('.dart') && !f.path.contains('/dev/'))
        f.path: f.readAsLinesSync().where(
          (l) => l.startsWith('import ') || l.startsWith('export '),
        ),
  };

  Iterable<String> offenders(
    bool Function(String path) where,
    bool Function(String line) what,
  ) => [
    for (final MapEntry(key: path, value: lines) in files.entries)
      if (where(path))
        for (final line in lines)
          if (what(line)) '$path: $line',
  ];

  test('only the data layer talks to the plugin and the storage', () {
    expect(
      offenders(
        (p) => !p.contains('/data/') && p != 'lib/core/v2ray_box_types.dart',
        (l) =>
            l.contains('package:v2ray_box/') ||
            l.contains('package:shared_preferences/'),
      ),
      isEmpty,
    );
  });

  test('the domain knows neither Flutter, Riverpod nor the other layers', () {
    expect(
      offenders(
        (p) => p.contains('/domain/'),
        (l) =>
            l.contains('package:') ||
            l.contains('/data/') ||
            l.contains('/presentation/'),
      ),
      isEmpty,
    );
  });

  test('the presentation does not reach into the data layer', () {
    expect(
      offenders(
        (p) => p.contains('/presentation/'),
        (l) => l.contains('/data/'),
      ),
      isEmpty,
    );
  });
}
