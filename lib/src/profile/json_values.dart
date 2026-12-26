/// [map] without its null values.
Map<String, dynamic> withoutNulls(Map<String, dynamic> map) => {
  for (final MapEntry(:key, :value) in map.entries) key: ?value,
};

/// The enum value called [name], or [fallback].
T enumByName<T extends Enum>(List<T> values, Object? name, T fallback) =>
    values.where((v) => v.name == name).firstOrNull ?? fallback;

/// [text] with empty strings turned into null.
String? nullIfEmpty(String? text) => text == null || text.isEmpty ? null : text;

/// The trimmed, non-empty parts of a comma-separated list.
List<String> splitList(String? text) => [
  for (final part in (text ?? '').split(','))
    if (part.trim().isNotEmpty) part.trim(),
];
