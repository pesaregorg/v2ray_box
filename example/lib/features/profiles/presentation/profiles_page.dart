import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/v2ray_box_types.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/layout.dart';
import '../../connection/presentation/connection_controller.dart';
import '../domain/profile_library.dart';
import '../domain/saved_profile.dart';
import 'add_sheet.dart';
import 'group_sheet.dart';
import 'profiles_controller.dart';
import 'widgets/profile_tile.dart';
import 'widgets/subscription_header.dart';

/// What a tap on an entry does.
enum ListMode {
  /// Chooses the entry for the connection.
  choose,

  /// Collects several entries.
  pick,

  /// Drags entries to another place.
  arrange,
}

/// The user's servers, configurations and subscriptions.
class ProfilesPage extends ConsumerStatefulWidget {
  const ProfilesPage({super.key});

  @override
  ConsumerState<ProfilesPage> createState() => _ProfilesPageState();
}

class _ProfilesPageState extends ConsumerState<ProfilesPage> {
  var _mode = ListMode.choose;
  final _picked = <String>{};
  final _collapsed = <String>{};

  ProfilesController get _profiles =>
      ref.read(profilesControllerProvider.notifier);

  void _setMode(ListMode mode, [String? first]) => setState(() {
    _mode = mode;
    _picked.clear();
    if (first != null) _picked.add(first);
  });

  void _onTap(SavedProfile entry) {
    if (_mode == ListMode.pick) {
      setState(() {
        if (!_picked.remove(entry.id)) _picked.add(entry.id);
      });
    } else if (_mode == ListMode.choose) {
      run(
        () =>
            ref.read(connectionControllerProvider.notifier).select([entry.id]),
      );
    }
  }

  void _test(Iterable<SavedProfile> entries, PingMode mode) => run(
    () => ref.read(delayTestControllerProvider.notifier).run(entries, mode),
  );

  Future<void> _refreshAll(ProfileLibrary library) async {
    var failed = 0;
    for (final s in library.subscriptions) {
      if (!await run(() => _profiles.refreshSubscription(s.id))) failed++;
    }
    if (failed == 0) showMessage('Subscriptions updated');
  }

  Future<void> _deletePicked() async {
    final count = _picked.length;
    if (await confirm(
      context,
      title: count == 1 ? 'Delete this entry?' : 'Delete $count entries?',
      text: 'Servers of a subscription come back with its next update.',
      action: 'Delete',
    )) {
      await run(() => _profiles.change((l) => l.remove({..._picked})));
      _setMode(ListMode.choose);
    }
  }

  @override
  Widget build(BuildContext context) {
    final library =
        ref.watch(profilesControllerProvider).value ?? const ProfileLibrary();
    final test = ref.watch(delayTestControllerProvider);
    final own = library.section(null);
    final gutter = gutterOf(context);
    return Column(
      children: [
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 880),
              child: CustomScrollView(
                slivers: [
                  SliverPadding(
                    padding: EdgeInsetsDirectional.symmetric(
                      horizontal: gutter,
                    ),
                    sliver: SliverMainAxisGroup(
                      slivers: [
                        SliverToBoxAdapter(child: _title(library, test)),
                        if (library.profiles.isEmpty &&
                            library.subscriptions.isEmpty)
                          SliverToBoxAdapter(
                            child: EmptyState(
                              icon: Icons.dns_outlined,
                              title: 'No servers yet',
                              text:
                                  'Add a share link, a subscription or a core '
                                  'configuration to start.',
                              action: FilledButton(
                                onPressed: () => showAddSheet(context),
                                child: const Text('Add server'),
                              ),
                            ),
                          ),
                        if (own.isNotEmpty) ...[
                          if (library.subscriptions.isNotEmpty)
                            const SliverToBoxAdapter(
                              child: _SectionTitle('My servers'),
                            ),
                          _list(own),
                        ],
                        for (final s in library.subscriptions) ...[
                          SliverToBoxAdapter(
                            child: SubscriptionHeader(
                              subscription: s,
                              count: library.section(s.id).length,
                              collapsed: _collapsed.contains(s.id),
                              onToggle: () => setState(() {
                                if (!_collapsed.remove(s.id)) {
                                  _collapsed.add(s.id);
                                }
                              }),
                            ),
                          ),
                          if (!_collapsed.contains(s.id))
                            _list(library.section(s.id)),
                        ],
                        const SliverToBoxAdapter(child: SizedBox(height: 24)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_mode == ListMode.pick) _pickBar(library),
      ],
    );
  }

  Widget _title(ProfileLibrary library, DelayTest test) {
    final hasServers = library.profiles.any((p) => p is ServerEntry);
    if (_mode == ListMode.arrange) {
      return PageTitle(
        'Arrange',
        actions: [
          FilledButton(
            onPressed: () => _setMode(ListMode.choose),
            child: const Text('Done'),
          ),
        ],
      );
    }
    return PageTitle(
      _mode == ListMode.pick ? '${_picked.length} selected' : 'Servers',
      actions: _mode == ListMode.pick
          ? [
              TextButton(
                onPressed: () => _setMode(ListMode.choose),
                child: const Text('Cancel'),
              ),
            ]
          : [
              if (test.isRunning)
                Padding(
                  padding: const EdgeInsetsDirectional.symmetric(
                    horizontal: 12,
                  ),
                  child: Text(
                    '${test.total - test.pending.length} of ${test.total}',
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                )
              else if (hasServers)
                PopupMenuButton<PingMode>(
                  tooltip: 'Test all delays',
                  icon: const Icon(Icons.speed_outlined),
                  onSelected: (mode) => _test(library.profiles, mode),
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: PingMode.real,
                      child: Text('Test all through the proxy'),
                    ),
                    PopupMenuItem(
                      value: PingMode.tcp,
                      child: Text('Test all with a TCP connect'),
                    ),
                  ],
                ),
              if (library.profiles.isNotEmpty)
                PopupMenuButton<VoidCallback>(
                  tooltip: 'More',
                  onSelected: (action) => action(),
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: () =>
                          run(() => _profiles.change((l) => l.sortedByDelay())),
                      child: const Text('Sort by delay'),
                    ),
                    PopupMenuItem(
                      value: () => _setMode(ListMode.arrange),
                      child: const Text('Arrange by hand'),
                    ),
                    PopupMenuItem(
                      value: () => _setMode(ListMode.pick),
                      child: const Text('Select several'),
                    ),
                    if (library.subscriptions.isNotEmpty)
                      PopupMenuItem(
                        value: () => _refreshAll(library),
                        child: const Text('Update subscriptions'),
                      ),
                  ],
                ),
              const SizedBox(width: 4),
              FilledButton.icon(
                onPressed: () => showAddSheet(context),
                icon: const Icon(Icons.add),
                label: const Text('Add'),
              ),
            ],
    );
  }

  Widget _list(List<SavedProfile> entries) => DecoratedSliver(
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      borderRadius: Corners.panel,
    ),
    sliver: SliverPadding(
      padding: const EdgeInsetsDirectional.symmetric(vertical: 8),
      sliver: SliverReorderableList(
        itemCount: entries.length,
        onReorderItem: (from, to) =>
            run(() => _profiles.change((l) => l.move(entries[from].id, to))),
        itemBuilder: (context, i) => ProfileTile(
          key: ValueKey(entries[i].id),
          entry: entries[i],
          index: i,
          mode: _mode,
          picked: _picked.contains(entries[i].id),
          onTap: () => _onTap(entries[i]),
          onLongPress: _mode == ListMode.choose
              ? () => _setMode(ListMode.pick, entries[i].id)
              : null,
          onTest: () => _test([entries[i]], PingMode.real),
        ),
      ),
    ),
  );

  Widget _pickBar(ProfileLibrary library) {
    final picked = [
      for (final p in library.profiles)
        if (_picked.contains(p.id)) p,
    ];
    final canGroup = picked.length > 1 && picked.every((p) => p is ServerEntry);
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: 16,
          vertical: 10,
        ),
        child: Row(
          spacing: 8,
          children: [
            Expanded(
              child: FilledButton(
                onPressed: canGroup
                    ? () async {
                        if (await showGroupSheet(context, [..._picked])) {
                          _setMode(ListMode.choose);
                        }
                      }
                    : null,
                child: const Text('Use together'),
              ),
            ),
            IconButton(
              tooltip: 'Test delay',
              onPressed: picked.isEmpty
                  ? null
                  : () => _test(picked, PingMode.real),
              icon: const Icon(Icons.speed_outlined),
            ),
            IconButton(
              tooltip: 'Delete',
              onPressed: picked.isEmpty ? null : _deletePicked,
              icon: const Icon(Icons.delete_outline),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.fromSTEB(4, 8, 4, 10),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );
}
