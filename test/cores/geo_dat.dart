import 'dart:convert';
import 'dart:io';

/// Writes tiny `geosite.dat` and `geoip.dat` files in Xray's protobuf format.
Future<void> writeGeoFiles(
  String directory, {
  required Map<String, List<String>> sites,
  required Map<String, List<String>> ips,
}) async {
  List<int> field(int number, List<int> bytes) => [
    number << 3 | 2,
    bytes.length, // enough for the short messages used here
    ...bytes,
  ];
  await File('$directory/geosite.dat').writeAsBytes([
    for (final MapEntry(:key, :value) in sites.entries)
      ...field(1, [
        ...field(1, utf8.encode(key.toUpperCase())),
        for (final domain in value)
          ...field(2, [1 << 3, 2, ...field(2, utf8.encode(domain))]),
      ]),
  ]);
  await File('$directory/geoip.dat').writeAsBytes([
    for (final MapEntry(:key, :value) in ips.entries)
      ...field(1, [
        ...field(1, utf8.encode(key.toUpperCase())),
        for (final cidr in value)
          ...field(2, [
            ...field(1, InternetAddress(cidr.split('/')[0]).rawAddress),
            2 << 3,
            int.parse(cidr.split('/')[1]),
          ]),
      ]),
  ]);
}
