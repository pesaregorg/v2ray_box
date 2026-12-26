import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// A DNS server on loopback that knows only [names].
class FakeDns {
  FakeDns._(this._socket);

  final RawDatagramSocket _socket;
  final List<String> queries = [];

  String get address => '127.0.0.1:${_socket.port}';

  static Future<FakeDns> start(Map<String, String> names) async {
    final socket = await RawDatagramSocket.bind(
      InternetAddress.loopbackIPv4,
      0,
    );
    final dns = FakeDns._(socket);
    socket.listen((event) {
      final packet = event == RawSocketEvent.read ? socket.receive() : null;
      if (packet == null) return;
      final (name, type) = readQuestion(packet.data);
      dns.queries.add(name);
      final ip = type == 1 ? names[name] : null;
      socket.send(_answer(packet.data, ip), packet.address, packet.port);
    });
    return dns;
  }

  void stop() => _socket.close();
}

/// Name and type of the first question in [packet].
(String, int) readQuestion(Uint8List packet) {
  final labels = <String>[];
  var i = 12;
  while (packet[i] != 0) {
    labels.add(ascii.decode(packet.sublist(i + 1, i + 1 + packet[i])));
    i += packet[i] + 1;
  }
  return (labels.join('.').toLowerCase(), packet[i + 1] << 8 | packet[i + 2]);
}

int _questionEnd(Uint8List packet) {
  var i = 12;
  while (packet[i] != 0) {
    i += packet[i] + 1;
  }
  return i + 5;
}

Uint8List _answer(Uint8List query, String? ip) => Uint8List.fromList([
  ...query.sublist(0, 2),
  0x81, 0x80, 0, 1, 0, ip == null ? 0 : 1, 0, 0, 0, 0, //
  ...query.sublist(12, _questionEnd(query)),
  if (ip != null) ...[
    0xc0, 12, 0, 1, 0, 1, 0, 0, 0, 60, 0, 4, //
    ...InternetAddress(ip).rawAddress,
  ],
]);

/// Asks the DNS server on UDP [port] for the A record of [name].
Future<String?> askDns(int port, String name) async {
  final socket = await RawDatagramSocket.bind(InternetAddress.loopbackIPv4, 0);
  final query = Uint8List.fromList([
    0, 7, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, //
    for (final label in name.split('.')) ...[
      label.length,
      ...ascii.encode(label),
    ],
    0, 0, 1, 0, 1,
  ]);
  try {
    socket.send(query, InternetAddress.loopbackIPv4, port);
    await for (final event in socket.timeout(const Duration(seconds: 6))) {
      final data = event == RawSocketEvent.read ? socket.receive()?.data : null;
      if (data == null) continue;
      if (data[7] == 0) return null;
      return InternetAddress.fromRawAddress(
        data.sublist(data.length - 4),
      ).address;
    }
    return null;
  } finally {
    socket.close();
  }
}
