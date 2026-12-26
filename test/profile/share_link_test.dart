import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:v2ray_box/v2ray_box.dart';

const _id = 'b831381d-6324-4d53-ad4f-8cda48b30811';

String _vmess(Map<String, Object?> json) =>
    'vmess://${base64.encode(utf8.encode(jsonEncode(json)))}';

void main() {
  group('round trip', () {
    for (final link in [
      'vless://$_id@example.com:443?encryption=none&flow=xtls-rprx-vision'
          '&security=reality&sni=a.com&fp=chrome&pbk=KEY&sid=ab&spx=%2F&pqv=PQ'
          '#%F0%9F%87%A9%20one%2Ftwo',
      'vless://$_id@[2001:db8::1]:443?encryption=mlkem768x25519plus.native.0rtt.K'
          '&type=xhttp&host=h.com&path=%2Fx%3Fa%3Db&mode=packet-up'
          '&extra=%7B%22noGRPCHeader%22%3Atrue%7D&security=tls&sni=s.com'
          '&alpn=h2%2Chttp%2F1.1&ech=AA%2BB%3D&pcs=aa&vcn=n.com&insecure=1',
      'vless://$_id@1.2.3.4:80?type=ws&path=%2Fws%3Fed%3D2048&host=h.com#w',
      'vless://$_id@1.2.3.4:80?type=grpc&serviceName=s&authority=a&mode=multi',
      'vless://$_id@1.2.3.4:80?type=kcp&seed=s&headerType=srtp&mtu=1350&tti=50',
      'vless://$_id@1.2.3.4:80?type=tcp&headerType=http&host=a,b&path=%2F',
      'vless://$_id@1.2.3.4:80?type=httpupgrade&path=%2F&fm=%7B%7D',
      'vmess://$_id@1.2.3.4:80?encryption=auto&type=ws&ech=x&security=tls',
      'trojan://p%40ss%3Aword@example.com:443?sni=a.com#t',
      'trojan://pass@example.com:443?security=none#t',
      'ss://YWVzLTI1Ni1nY206cGFzcw@1.2.3.4:8388#s',
      'ss://2022-blake3-aes-128-gcm:a%2Bb%3D%3D%3Ac%2Fd@1.2.3.4:8388#s',
      'ss://YWVzLTI1Ni1nY206cGFzcw@1.2.3.4:80/?plugin=obfs-local%3Bobfs%3Dtls',
      'hysteria2://a%3Ab@example.com:443?sni=a.com&obfs=salamander'
          '&obfs-password=pw&mport=20000-30000&hop-interval=20&pinSHA256=aa',
      'hy2://pw@example.com:443,5000-6000/?insecure=1#multi',
      'hysteria://example.com:443?auth=a&peer=p.com&upmbps=10&downmbps=20'
          '&obfs=xplus&obfsParam=o&alpn=hysteria&insecure=1#h',
      'tuic://$_id:p%3Aw@example.com:443?congestion_control=bbr'
          '&udp_relay_mode=native&alpn=h3&sni=a.com#t',
      'wireguard://a%2Bb%3D@1.2.3.4:51820?publickey=c%2Fd%3D&presharedkey=e'
          '&address=10.0.0.2%2F32,fd00::2%2F128&reserved=1,2,3&mtu=1280#w',
      'ssh://root:pw@1.2.3.4:22?hk=ssh-ed25519%20AAAA#ssh',
      'ssh://root@1.2.3.4:22?pk=KEY',
      'socks://dXNlcjpwYXNz@1.2.3.4:1080#s',
      'socks4a://1.2.3.4:1080',
      'http://user:pass@1.2.3.4:8080#h',
      'https://user:pass@example.com:8443?sni=a.com#h',
      'anytls://pw@example.com:443?sni=a.com&insecure=1#a',
      'naive+https://user:pass@example.com:443?extra-headers=A%3A%20b#n',
      'naive+quic://user:pass@example.com:443',
      'snell://psk@example.com:443?version=4&obfs=http&obfs-host=a.com',
      'masque://key@example.com:443?publickey=p&address=172.16.0.2%2F32'
          '&alpn=h3&sni=a.com&path=%2Fp#m',
    ]) {
      test(link.length > 60 ? link.substring(0, 60) : link, () {
        final profile = ProxyProfile.parse(link);
        final again = ProxyProfile.parse(profile.toLink());
        expect(again.toJson(), profile.toJson());
        expect(
          ProxyProfile.fromJson(
            jsonDecode(jsonEncode(profile)) as Map<String, dynamic>,
          ),
          profile,
        );
      });
    }

    test('VMess base64 JSON', () {
      for (final extra in <Map<String, Object?>>[
        {'net': 'ws', 'host': 'h.com', 'path': '/p', 'tls': 'tls', 'sni': 's'},
        {'net': 'grpc', 'type': 'multi', 'path': 'svc', 'host': 'auth'},
        {'net': 'kcp', 'type': 'srtp', 'path': 'seed'},
        {'net': 'tcp', 'type': 'http', 'host': 'a,b', 'path': '/'},
        {'net': 'xhttp', 'type': 'packet-up', 'host': 'h', 'path': '/x'},
      ]) {
        final profile = ProxyProfile.parse(
          _vmess({
            'v': '2',
            'ps': 'نام',
            'add': 'example.com',
            'port': 443,
            'id': _id,
            'aid': 0,
            'scy': 'auto',
            ...extra,
          }),
        );
        expect(profile.name, 'نام');
        expect(ProxyProfile.parse(profile.toLink()), profile);
      }
    });
  });

  group('field mapping', () {
    test('VLESS REALITY', () {
      final p = ProxyProfile.parse(
        'vless://$_id@[::1]:443?security=reality&pbk=K&sid=ab&type=raw#%20x',
      );
      expect(p.address, '::1');
      expect(p.username, _id);
      expect(p.tls.publicKey, 'K');
      expect(p.transport.type, TransportType.tcp);
      expect(p.name, 'x');
    });

    test('VMess gRPC reads its overloaded fields', () {
      final p = ProxyProfile.parse(
        _vmess({
          'add': 'a.com',
          'port': '443',
          'id': _id,
          'net': 'grpc',
          'type': 'multi',
          'path': 'svc',
          'host': 'auth',
        }),
      );
      expect(p.transport.serviceName, 'svc');
      expect(p.transport.authority, 'auth');
      expect(p.transport.mode, 'multi');
      expect(p.transport.path, isNull);
    });

    test('Hysteria2 port list in the authority', () {
      final p = ProxyProfile.parse('hy2://pw@a.com:443,5000-6000/?sni=b');
      expect(p.port, 443);
      expect(p.options[ProfileOption.ports], '443,5000-6000');
    });
  });

  group('links seen in the wild', () {
    test('missing fragment, slash before the query, HTML ampersands', () {
      final p = ProxyProfile.parse(
        ' vless://$_id@a.com:443/?type=ws&amp;security=tls&amp;path=/ws \n',
      );
      expect(p.name, '');
      expect(p.transport.path, '/ws');
      expect(p.tls.security, TlsSecurity.tls);
    });

    test('unescaped names and broken escapes', () {
      expect(
        ProxyProfile.parse('trojan://p@a.com:443#50% off سرور').name,
        '50% off سرور',
      );
    });

    test('base64 with and without padding, standard and URL alphabets', () {
      const user = 'aes-256-gcm:p?>~a';
      final encoded = base64.encode(utf8.encode(user));
      for (final form in [
        encoded,
        encoded.replaceAll('=', ''),
        encoded.replaceAll('+', '-').replaceAll('/', '_'),
        Uri.encodeComponent(encoded),
      ]) {
        final p = ProxyProfile.parse('ss://$form@1.2.3.4:80');
        expect(p.password, 'p?>~a', reason: form);
      }
    });

    test('legacy Shadowsocks: everything in base64', () {
      final body = base64.encode(utf8.encode('aes-128-gcm:p@ss@1.2.3.4:80'));
      final p = ProxyProfile.parse('ss://$body#n%20m');
      expect(p.password, 'p@ss');
      expect(p.address, '1.2.3.4');
      expect(p.port, 80);
      expect(p.name, 'n m');
    });

    test('IPv6 without brackets', () {
      final p = ProxyProfile.parse('trojan://p@2001:db8::1:443');
      expect((p.address, p.port), ('2001:db8::1', 443));
    });

    test('parameter names in any spelling', () {
      final p = ProxyProfile.parse(
        'tuic://$_id:p@a.com:443?congestion-control=cubic&allow_insecure=1',
      );
      expect(p.options[ProfileOption.congestionControl], 'cubic');
      expect(p.tls.insecure, isTrue);
    });
  });

  test('what is not a usable link throws and never echoes credentials', () {
    for (final bad in [
      '',
      'hello',
      'vless://',
      'vless://$_id@a.com',
      'vless://$_id@a.com:0',
      'vless://$_id@a.com:70000',
      'vless://$_id@:443',
      'vless://@a.com:443',
      'vless://$_id@a.com:443?type=warp-drive',
      'vmess://not-base64!',
      'vmess://${base64.encode(utf8.encode('[]'))}',
      _vmess({'add': 'a.com', 'port': 'x', 'id': _id}),
      'ss://hidden-secret',
      'ss://hidden-secret@a.com:1',
      'hy2://hidden-secret@a.com:1-99999',
      'wireguard://hidden-secret@a.com:1',
      'https://example.com/sub?token=hidden-secret',
      'ftp://a.com:21',
      'ssr://abcdef',
    ]) {
      expect(ProxyProfile.tryParse(bad), isNull, reason: bad);
      try {
        ProxyProfile.parse(bad);
      } on FormatException catch (e) {
        expect('$e', isNot(contains('hidden-secret')));
        expect('$e', isNot(contains(_id)));
      }
    }
  });

  test('toString leaves the credentials out', () {
    final p = ProxyProfile.parse('trojan://hidden-secret@a.com:443#n');
    expect('$p', isNot(contains('hidden-secret')));
  });

  group('supports', () {
    String? reason(String link, CoreEngine engine) =>
        ProxyProfile.parse(link).unsupportedReason(engine);

    test('each core refuses what it does not have, naming the other', () {
      for (final link in [
        'tuic://$_id:p@a.com:443',
        'hysteria://a.com:443?auth=a',
        'anytls://p@a.com:443',
        'vless://$_id@a.com:443?security=tls&type=http',
        'vless://$_id@8.8.8.8:80',
        'trojan://p@a.com:443?insecure=1',
        'ss://YWVzLTI1Ni1jZmI6cA@1.2.3.4:80',
      ]) {
        expect(reason(link, CoreEngine.xray), isNotNull, reason: link);
      }
      for (final link in [
        'vless://$_id@a.com:443?security=tls&type=xhttp',
        'vless://$_id@a.com:443?encryption=mlkem768x25519plus.x',
        'vmess://$_id@a.com:443?type=kcp',
        'trojan://p@a.com:443?pcs=aa',
        'masque://k@a.com:443?publickey=p',
      ]) {
        expect(reason(link, CoreEngine.singbox), contains('Xray'));
        expect(reason(link, CoreEngine.xray), isNull, reason: link);
      }
    });

    test('plaintext VLESS to a private address is fine on Xray', () {
      expect(reason('vless://$_id@192.168.1.2:80', CoreEngine.xray), isNull);
      expect(reason('vless://$_id@nas.lan:80', CoreEngine.xray), isNull);
    });

    test('a detour counts too', () {
      final p = ProxyProfile.parse(
        'trojan://p@a.com:443',
      ).copyWith(detour: ProxyProfile.parse('tuic://$_id:p@b.com:443'));
      expect(p.unsupportedReason(CoreEngine.xray), startsWith('Detour: TUIC'));
      expect(p.supports(CoreEngine.singbox), isTrue);
    });

    test('AmneziaWG runs on neither', () {
      const link = 'wg://k@a.com:1?publickey=p&jc=4';
      expect(reason(link, CoreEngine.xray), isNotNull);
      expect(reason(link, CoreEngine.singbox), isNotNull);
    });
  });
}
