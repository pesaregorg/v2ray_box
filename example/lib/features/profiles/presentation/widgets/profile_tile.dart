import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/v2ray_box_types.dart';
import '../../../../core/widgets/feedback.dart';
import '../../../../core/widgets/layout.dart';
import '../../domain/saved_profile.dart';
import '../profile_page.dart';
import '../profiles_controller.dart';
import '../profiles_page.dart';
import '../share_sheet.dart';
import 'profile_text.dart';

/// One row of the list.
class ProfileTile extends ConsumerWidget {
  const ProfileTile({
    super.key,
    required this.entry,
    required this.index,
    required this.mode,
    required this.picked,
    required this.onTap,
    required this.onLongPress,
    required this.onTest,
  });

  final SavedProfile entry;

  /// Place in the section, for dragging.
  final int index;
  final ListMode mode;
  final bool picked;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final VoidCallback onTest;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chosen = ref.watch(
      profilesControllerProvider.select(
        (l) => l.value?.selectedIds.contains(entry.id) ?? false,
      ),
    );
    final (pending, live) = ref.watch(
      delayTestControllerProvider.select(
        (t) => (t.pending.contains(entry.id), t.live[entry.id]),
      ),
    );
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final oneCore =
        CoreEngine.values
            .where((e) => entry.unsupportedReason(e) == null)
            .length ==
        1;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: mode == ListMode.arrange ? null : onTap,
        onLongPress: onLongPress,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 64),
          child: Row(
            children: [
              SizedBox(
                width: 56,
                child: switch (mode) {
                  ListMode.pick => Checkbox(
                    value: picked,
                    onChanged: (_) => onTap(),
                  ),
                  _ => Icon(
                    chosen ? Icons.check_circle : Icons.circle_outlined,
                    color: chosen ? scheme.primary : scheme.outlineVariant,
                    semanticLabel: chosen ? 'Selected' : null,
                  ),
                },
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsetsDirectional.symmetric(vertical: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        entry.name,
                        style: theme.textTheme.titleSmall!.copyWith(
                          fontSize: 15,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        oneCore && entry is ServerEntry
                            ? '${profileKind(entry)} · ${profileCores(entry)}'
                            : profileKind(entry),
                        style: theme.textTheme.bodySmall!.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              DelayLabel(live ?? entry.delay, pending: pending),
              if (mode == ListMode.arrange)
                ReorderableDragStartListener(
                  index: index,
                  child: const Padding(
                    padding: EdgeInsetsDirectional.all(16),
                    child: Icon(Icons.drag_handle, semanticLabel: 'Drag'),
                  ),
                )
              else if (mode == ListMode.choose)
                _menu(context, ref)
              else
                const SizedBox(width: 20),
            ],
          ),
        ),
      ),
    );
  }

  Widget _menu(BuildContext context, WidgetRef ref) {
    final link = switch (entry) {
      final ServerEntry server => server.link,
      ConfigEntry() => null,
    };
    return PopupMenuButton<VoidCallback>(
      tooltip: 'Actions for ${entry.name}',
      icon: Icon(
        Icons.more_vert,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
      onSelected: (action) => action(),
      itemBuilder: (_) => [
        PopupMenuItem(
          value: () => openPage<void>(context, ProfilePage(entry.id)),
          child: const Text('Details'),
        ),
        if (entry is ServerEntry)
          PopupMenuItem(value: onTest, child: const Text('Test delay')),
        if (link != null)
          PopupMenuItem(
            value: () => showShareSheet(context, entry.name, link),
            child: const Text('Share'),
          ),
        PopupMenuItem(
          value: () => renameProfile(context, ref, entry),
          child: const Text('Rename'),
        ),
        PopupMenuItem(
          value: () => deleteProfile(context, ref, entry),
          child: const Text('Delete'),
        ),
      ],
    );
  }
}

Future<void> renameProfile(
  BuildContext context,
  WidgetRef ref,
  SavedProfile entry,
) async {
  final controller = ref.read(profilesControllerProvider.notifier);
  final name = await askText(
    context,
    title: 'Name',
    value: entry.name,
    validate: (v) => v.isEmpty ? 'Enter a name.' : null,
  );
  if (name != null) {
    await run(() => controller.change((l) => l.replace(entry.renamed(name))));
  }
}

/// True when the entry was deleted.
Future<bool> deleteProfile(
  BuildContext context,
  WidgetRef ref,
  SavedProfile entry,
) async {
  final controller = ref.read(profilesControllerProvider.notifier);
  return await confirm(
        context,
        title: 'Delete ${entry.name}?',
        text: entry.subscriptionId == null
            ? 'You need its link to add it again.'
            : 'It comes back with the next update of its subscription.',
        action: 'Delete',
      ) &&
      await run(() => controller.change((l) => l.remove({entry.id})));
}
