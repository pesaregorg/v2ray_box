import 'dart:convert';
import 'dart:io';

import 'shell.dart';

/// A small JSON file of settings, kept in memory and written on change.
class SettingsStore {
  SettingsStore._(this._path, this._values);

  final String _path;
  final Map<String, dynamic> _values;
  Future<void> _writing = Future.value();

  /// Reads [path]. A missing or damaged file counts as empty, because a broken
  /// setting must not keep the app from starting.
  static Future<SettingsStore> open(String path) async {
    var values = <String, dynamic>{};
    try {
      final json = jsonDecode(await File(path).readAsString());
      if (json is Map<String, dynamic>) values = json;
    } on FileSystemException {
      // First start.
    } on FormatException {
      // Start over.
    }
    return SettingsStore._(path, values);
  }

  /// The value under [key], or null.
  Object? operator [](String key) => _values[key];

  /// Saves [value] under [key]; null removes it.
  Future<void> set(String key, Object? value) {
    if (value == null) {
      _values.remove(key);
    } else {
      _values[key] = value;
    }
    return _writing = _writing
        .catchError((_) {})
        .then((_) => writePrivateFile(_path, jsonEncode(_values)));
  }
}
