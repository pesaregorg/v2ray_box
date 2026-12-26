import '../../../core/v2ray_box_types.dart';
import 'saved_profile.dart';
import 'saved_subscription.dart';

/// Everything on the Profiles screen, and what the next connection will use.
///
/// Immutable: every change returns a new library. The rules live here, so that
/// they can be tested without Flutter, storage or the plugin.
class ProfileLibrary {
  const ProfileLibrary({
    this.profiles = const [],
    this.subscriptions = const [],
    this.selectedIds = const [],
    this.group = OutboundGroupType.urlTest,
  });

  factory ProfileLibrary.fromJson(Map<String, dynamic> json) => ProfileLibrary(
    profiles: [
      for (final p in json['profiles'] as List)
        SavedProfile.fromJson(Map<String, dynamic>.from(p as Map)),
    ],
    subscriptions: [
      for (final s in json['subscriptions'] as List)
        SavedSubscription.fromJson(Map<String, dynamic>.from(s as Map)),
    ],
    selectedIds: (json['selected'] as List).cast<String>(),
    group: OutboundGroupType.values.byName(json['group'] as String),
  );

  final List<SavedProfile> profiles;
  final List<SavedSubscription> subscriptions;

  /// The entries to connect to: one, or several that form a group.
  final List<String> selectedIds;

  /// How the core picks among several [selected] servers.
  final OutboundGroupType group;

  /// The chosen entries, in list order.
  List<SavedProfile> get selected => [
    for (final p in profiles)
      if (selectedIds.contains(p.id)) p,
  ];

  bool get isGroup => selectedIds.length > 1;

  /// The entries of one section: a subscription, or null for the user's own.
  List<SavedProfile> section(String? subscriptionId) => [
    for (final p in profiles)
      if (p.subscriptionId == subscriptionId) p,
  ];

  SavedProfile? find(String? id) =>
      profiles.where((p) => p.id == id).firstOrNull;

  /// [entries] with their chains filled in: the profile of an entry with a
  /// [ServerEntry.detourId] carries the profile it is reached through.
  List<SavedProfile> resolve(List<SavedProfile> entries) => [
    for (final e in entries)
      if (e is ServerEntry && _chain(e.detourId, {e.id}) != null)
        e.withProfile(e.profile.copyWith(detour: _chain(e.detourId, {e.id})))
      else
        e,
  ];

  /// [seen] ends a chain that leads back to itself.
  ProxyProfile? _chain(String? id, Set<String> seen) {
    final entry = find(id);
    if (entry is! ServerEntry || seen.contains(id)) return null;
    return entry.namedProfile.copyWith(
      detour: _chain(entry.detourId, {...seen, entry.id}),
    );
  }

  /// Why [engine] cannot run the selection, or null when it can. A complete
  /// configuration always runs: it is started with the core it was written for.
  String? unsupportedReason(CoreEngine engine) {
    for (final p in resolve(selected).whereType<ServerEntry>()) {
      if (p.unsupportedReason(engine) case final reason?) {
        return isGroup ? '${p.name}: $reason' : reason;
      }
    }
    return isGroup ? groupUnsupportedReason(group, engine) : null;
  }

  /// Adds [added] at the top and selects the first one when nothing was
  /// selected before.
  ProfileLibrary add(List<SavedProfile> added) => _copy(
    profiles: [...added, ...profiles],
    selectedIds: selected.isEmpty && added.isNotEmpty ? [added.first.id] : null,
  );

  ProfileLibrary replace(SavedProfile entry) =>
      _copy(profiles: [for (final p in profiles) p.id == entry.id ? entry : p]);

  /// Removes entries, also from the selection and from the chains they are
  /// part of.
  ProfileLibrary remove(Set<String> ids) => _copy(
    profiles: [
      for (final p in profiles)
        if (!ids.contains(p.id))
          p is ServerEntry && ids.contains(p.detourId) ? p.withDetour(null) : p,
    ],
    selectedIds: [
      for (final id in selectedIds)
        if (!ids.contains(id)) id,
    ],
  );

  ProfileLibrary select(List<String> ids, [OutboundGroupType? group]) =>
      _copy(selectedIds: ids, group: group);

  /// Moves an entry of a section to [index] within that section.
  ProfileLibrary move(String id, int index) {
    final entry = find(id)!;
    final reordered = section(entry.subscriptionId)
      ..removeWhere((p) => p.id == id);
    reordered.insert(index.clamp(0, reordered.length), entry);
    return _withSection(entry.subscriptionId, reordered);
  }

  /// Fastest first within every section, then untested, then unreachable.
  /// Entries with equal delays keep their order.
  ProfileLibrary sortedByDelay() {
    int rank(SavedProfile p) => switch (p.delay) {
      null => 1 << 30,
      failedDelay => 1 << 31,
      final delay => delay,
    };
    final indexed = profiles.indexed.toList()
      ..sort((a, b) {
        final byDelay = rank(a.$2).compareTo(rank(b.$2));
        return byDelay != 0 ? byDelay : a.$1.compareTo(b.$1);
      });
    return _copy(profiles: [for (final (_, p) in indexed) p]);
  }

  ProfileLibrary withDelays(Map<String, int> delays) => _copy(
    profiles: [
      for (final p in profiles)
        if (delays[p.id] case final delay? when p is ServerEntry)
          p.withDelay(delay)
        else
          p,
    ],
  );

  /// Stores [subscription] and the servers downloaded for it.
  ///
  /// A server that was in the list before keeps its entry, and with it the
  /// selection, the user's name for it, its chain and its last delay.
  ProfileLibrary withSubscription(
    SavedSubscription subscription,
    List<ProxyProfile> servers,
    String Function() newId,
  ) {
    final known = <ProxyProfile, List<ServerEntry>>{};
    for (final p in section(subscription.id).cast<ServerEntry>()) {
      known.putIfAbsent(_nameless(p.profile), () => []).add(p);
    }
    final entries = [
      for (final server in servers)
        if (known[_nameless(server)] case [_, ...] && final matches)
          matches.removeAt(0).withProfile(server)
        else
          ServerEntry(
            id: newId(),
            profile: server,
            subscriptionId: subscription.id,
          ),
    ];
    final gone = {
      for (final matches in known.values)
        for (final p in matches) p.id,
    };
    final isNew = !subscriptions.any((s) => s.id == subscription.id);
    final updated = remove(gone)
        ._withSection(subscription.id, entries)
        ._copy(
          subscriptions: [
            for (final s in subscriptions)
              s.id == subscription.id ? subscription : s,
            if (isNew) subscription,
          ],
        );
    return updated.selected.isEmpty && entries.isNotEmpty
        ? updated.select([entries.first.id])
        : updated;
  }

  ProfileLibrary renameSubscription(String id, String title) => _copy(
    subscriptions: [
      for (final s in subscriptions) s.id == id ? s.renamed(title) : s,
    ],
  );

  /// Removes a subscription with its servers.
  ProfileLibrary removeSubscription(String id) =>
      remove({for (final p in section(id)) p.id})._copy(
        subscriptions: [
          for (final s in subscriptions)
            if (s.id != id) s,
        ],
      );

  Map<String, dynamic> toJson() => {
    'profiles': [for (final p in profiles) p.toJson()],
    'subscriptions': [for (final s in subscriptions) s.toJson()],
    'selected': selectedIds,
    'group': group.name,
  };

  static ProxyProfile _nameless(ProxyProfile p) => p.copyWith(name: '');

  ProfileLibrary _withSection(String? id, List<SavedProfile> entries) => _copy(
    profiles: [
      for (final p in profiles)
        if (p.subscriptionId != id) p,
      ...entries,
    ],
  );

  ProfileLibrary _copy({
    List<SavedProfile>? profiles,
    List<SavedSubscription>? subscriptions,
    List<String>? selectedIds,
    OutboundGroupType? group,
  }) => ProfileLibrary(
    profiles: profiles ?? this.profiles,
    subscriptions: subscriptions ?? this.subscriptions,
    selectedIds: selectedIds ?? this.selectedIds,
    group: group ?? this.group,
  );
}

/// Why [engine] cannot run a group of kind [group], or null when it can.
String? groupUnsupportedReason(OutboundGroupType group, CoreEngine engine) =>
    switch (group) {
      OutboundGroupType.selector when engine != CoreEngine.singbox =>
        'Choosing a server by hand needs sing-box',
      OutboundGroupType.loadBalance when engine != CoreEngine.xray =>
        'Spreading the load needs Xray',
      _ => null,
    };
