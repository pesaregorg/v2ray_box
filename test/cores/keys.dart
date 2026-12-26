import 'dart:io';

import 'package:v2ray_box/v2ray_box.dart';

import 'cores.dart';

const uuid = 'b831381d-6324-4d53-ad4f-8cda48b30811';
const serverName = 'server.test';

/// Throw-away keys and certificates for one test run, made by the cores.
class TestKeys {
  TestKeys._(this._dir);

  final Directory _dir;
  late final String certificatePath = '${_dir.path}/cert.pem';
  late final String keyPath = '${_dir.path}/key.pem';
  late final String certificateSha256;
  late final String realityPrivate;
  late final String realityPublic;
  late final String mldsaSeed;
  late final String mldsaVerify;
  late final String vlessDecryption;
  late final String vlessEncryption;
  late final (String, String) wgServer;
  late final (String, String) wgClient;
  late final String echConfig;
  late final String echKey;

  /// A TLS 1.3 server for REALITY to borrow its handshake from.
  late final HttpServer realityTarget;

  static Future<String> _singbox(List<String> args) async =>
      '${(await Process.run(corePath(CoreEngine.singbox), args)).stdout}';

  static Future<TestKeys> create() async {
    final keys = TestKeys._(
      await Directory.systemTemp.createTemp('v2ray_keys'),
    );
    Future<String> xray(List<String> args) async =>
        '${(await Process.run(corePath(CoreEngine.xray), args)).stdout}';

    final pem = await _singbox(['generate', 'tls-keypair', serverName]);
    String block(String label) => RegExp(
      '-----BEGIN $label-----.*?-----END $label-----',
      dotAll: true,
    ).firstMatch(pem)![0]!;
    await File(keys.certificatePath).writeAsString(block('CERTIFICATE'));
    await File(keys.keyPath).writeAsString(block('PRIVATE KEY'));
    keys.certificateSha256 = RegExp('[0-9a-f]{64}').firstMatch(
      await xray(['tls', 'hash', '--cert', keys.certificatePath]),
    )![0]!;

    final reality = await generate(CoreEngine.xray, ['x25519']);
    keys.realityPrivate = reality['PrivateKey']!;
    keys.realityPublic = reality['Password (PublicKey)']!;
    final mldsa = await generate(CoreEngine.xray, ['mldsa65']);
    keys.mldsaSeed = mldsa['Seed']!;
    keys.mldsaVerify = mldsa['Verify']!;

    final vless = await xray(['vlessenc']);
    String field(String name) =>
        RegExp('"$name": "([^"]+)"').allMatches(vless).last[1]!;
    keys.vlessDecryption = field('decryption');
    keys.vlessEncryption = field('encryption');

    Future<(String, String)> wg() async {
      final pair = await generate(CoreEngine.singbox, [
        'generate',
        'wg-keypair',
      ]);
      return (pair['PrivateKey']!, pair['PublicKey']!);
    }

    keys.wgServer = await wg();
    keys.wgClient = await wg();

    final ech = await _singbox(['generate', 'ech-keypair', serverName]);
    final blocks = RegExp(
      '-----BEGIN ECH ([A-Z]+)-----(.*?)-----END',
      dotAll: true,
    ).allMatches(ech);
    for (final block in blocks) {
      final value = block[2]!.replaceAll(RegExp(r'\s'), '');
      if (block[1] == 'CONFIGS') {
        keys.echConfig = value;
      } else {
        keys.echKey = value;
      }
    }

    // REALITY hides an ML-DSA-65 signature only in a handshake whose
    // certificate chain is longer than 3500 bytes.
    final longChain = File('${keys._dir.path}/chain.pem');
    await longChain.writeAsString(
      List.filled(6, block('CERTIFICATE')).join('\n'),
    );
    keys.realityTarget = await HttpServer.bindSecure(
      InternetAddress.loopbackIPv4,
      0,
      SecurityContext()
        ..useCertificateChain(longChain.path)
        ..usePrivateKey(keys.keyPath),
    );
    // REALITY servers drop their probe connections without a goodbye.
    keys.realityTarget.listen(
      (r) => r.response.close(),
      onError: (Object _) {},
    );
    return keys;
  }

  Future<void> dispose() async {
    await realityTarget.close(force: true);
    await _dir.delete(recursive: true);
  }
}
