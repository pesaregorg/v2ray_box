import 'package:flutter_test/flutter_test.dart';
import 'package:v2ray_box_example/core/v2ray_box_types.dart';
import 'package:v2ray_box_example/features/profiles/domain/import_content.dart';
import 'package:v2ray_box_example/features/profiles/domain/profile_library.dart';
import 'package:v2ray_box_example/features/profiles/domain/saved_profile.dart';
import 'package:v2ray_box_example/features/profiles/domain/saved_subscription.dart';

import 'helpers.dart';

ServerEntry server(String id, {int? delay, String? subscription}) =>
    ServerEntry(
      id: id,
      profile: ProxyProfile.parse(vless(id, host: '$id.example.com')),
      delay: delay,
      subscriptionId: subscription,
    );

List<String> ids(Iterable<SavedProfile> entries) => [
  for (final e in entries) e.id,
];

void main() {
  group('import', () {
    test('tells links, subscriptions and configurations apart', () {
      expect(
        parseImport('  ${vless('A')}\n${vless('B')}\n'),
        isA<ImportedServers>().having((i) => i.servers.length, 'servers', 2),
      );
      expect(
        parseImport('https://example.com/sub?token=1'),
        isA<ImportedSubscription>(),
      );
      expect(
        parseImport('https://user:pass@example.com:8443#Proxy'),
        isA<ImportedServers>(),
      );
      expect(
        parseImport('{"remarks":"Mine","outbounds":[{"protocol":"freedom"}]}'),
        isA<ImportedConfig>().having((i) => i.name, 'name', 'Mine'),
      );
    });

    test('explains what is wrong', () {
      for (final text in [
        '',
        'hello',
        'vless://nothing',
        '{"outbounds":',
        '{"log":{}}',
      ]) {
        expect(() => parseImport(text), throwsFormatException, reason: text);
      }
    });
  });

  test('a configuration knows its core', () {
    expect(
      engineOfConfig('{"outbounds":[{"protocol":"vless"}]}'),
      CoreEngine.xray,
    );
    expect(
      engineOfConfig('{"outbounds":[{"type":"vless"}]}'),
      CoreEngine.singbox,
    );
    expect(engineOfConfig('{}'), null);
    expect(engineOfConfig('no json'), null);
  });

  group('library', () {
    test('selects the first server that is added', () {
      final library = const ProfileLibrary().add([server('a'), server('b')]);
      expect(library.selectedIds, ['a']);
      expect(library.add([server('c')]).selectedIds, ['a']);
    });

    test('removing cleans the selection and the chains', () {
      final library = const ProfileLibrary()
          .add([server('a').withDetour('b'), server('b')])
          .select(['a', 'b'])
          .remove({'b'});
      expect(library.selectedIds, ['a']);
      expect((library.find('a')! as ServerEntry).detourId, null);
    });

    test('sorts by delay with untested and dead servers last', () {
      final library = const ProfileLibrary().add([
        server('dead', delay: failedDelay),
        server('new'),
        server('slow', delay: 900),
        server('fast', delay: 80),
      ]).sortedByDelay();
      expect(ids(library.profiles), ['fast', 'slow', 'new', 'dead']);
    });

    test('moves within a section only', () {
      final library = const ProfileLibrary()
          .add([
            server('a'),
            server('x', subscription: 's'),
            server('b'),
            server('c'),
          ])
          .move('a', 2);
      expect(ids(library.section(null)), ['b', 'c', 'a']);
      expect(ids(library.section('s')), ['x']);
    });

    test('resolves chains and survives a circle', () {
      final library = const ProfileLibrary().add([
        server('a').withDetour('b'),
        server('b').withDetour('a'),
        server('c'),
      ]);
      final [a as ServerEntry, c as ServerEntry] = library.resolve([
        library.find('a')!,
        library.find('c')!,
      ]);
      expect(a.profile.detour?.address, 'b.example.com');
      expect(a.profile.detour?.detour, null);
      expect(c.profile.detour, null);
    });

    test('names the core and the group kind that do not fit', () {
      final library = const ProfileLibrary().add([
        ServerEntry(id: 't', profile: ProxyProfile.parse(tuic)),
        server('a'),
        server('b'),
      ]);
      expect(library.unsupportedReason(CoreEngine.xray), isNotNull);
      expect(library.unsupportedReason(CoreEngine.singbox), null);
      final manual = library.select(['a', 'b'], OutboundGroupType.selector);
      expect(manual.unsupportedReason(CoreEngine.xray), contains('sing-box'));
      expect(manual.unsupportedReason(CoreEngine.singbox), null);
      final config = const ProfileLibrary().add([
        const ConfigEntry(
          id: 'c',
          name: 'C',
          config: '{"outbounds":[{"type":"direct"}]}',
        ),
      ]);
      expect(config.unsupportedReason(CoreEngine.xray), null);
    });

    test('an updated subscription keeps what the user did', () {
      const subscription = SavedSubscription(
        id: 's',
        url: 'https://example.com/s',
        title: 'S',
      );
      var next = 0;
      ProxyProfile p(String name, String host) =>
          ProxyProfile.parse(vless(name, host: host));
      var library = const ProfileLibrary().withSubscription(subscription, [
        p('One', 'one.example.com'),
        p('Two', 'two.example.com'),
      ], () => 'n${next++}');
      library = library
          .replace(library.find('n1')!.renamed('Mine'))
          .withDelays({'n1': 77})
          .select(['n1']);

      library = library.withSubscription(subscription, [
        p('Two, renamed by the provider', 'two.example.com'),
        p('Three', 'three.example.com'),
      ], () => 'n${next++}');

      expect(library.subscriptions.length, 1);
      expect(ids(library.profiles), ['n1', 'n2']);
      expect(library.find('n1')!.name, 'Mine');
      expect(library.find('n1')!.delay, 77);
      expect(library.selectedIds, ['n1']);

      library = library.removeSubscription('s');
      expect(library.profiles, isEmpty);
      expect(library.subscriptions, isEmpty);
      expect(library.selected, isEmpty);
    });

    test('survives storage', () {
      final library = const ProfileLibrary()
          .add([
            server('a', delay: 5).renamed('Mine').withDetour('b'),
            server('b', subscription: 's'),
            const ConfigEntry(id: 'c', name: 'Raw', config: '{}'),
          ])
          .select(['a', 'b'], OutboundGroupType.selector);
      final copy = ProfileLibrary.fromJson(library.toJson());
      expect(copy.toJson(), library.toJson());
      expect(copy.group, OutboundGroupType.selector);
      expect(copy.find('c'), isA<ConfigEntry>());
    });
  });

  test('a subscription tells usage and days', () {
    final now = DateTime.utc(2026, 1, 1);
    final s = const SavedSubscription(id: 's', url: 'u', title: 'S').updated(
      Subscription(
        profiles: const [],
        userInfo: SubscriptionUserInfo(
          upload: 10,
          download: 30,
          total: 100,
          expire: now.add(const Duration(days: 3, hours: 1)),
        ),
      ),
      now,
    );
    expect(s.usage, 0.4);
    expect(s.daysLeft(now), 3);
    expect(s.daysLeft(now.add(const Duration(days: 4))), -1);
    expect(SavedSubscription.fromJson(s.toJson()).toJson(), s.toJson());
  });
}
