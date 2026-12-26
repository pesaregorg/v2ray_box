import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/v2ray_box_types.dart';
import '../../../../core/widgets/feedback.dart';
import '../../../../core/widgets/layout.dart';
import '../../../profiles/domain/profile_library.dart';
import '../../../profiles/presentation/add_sheet.dart';
import '../../../profiles/presentation/profiles_controller.dart';
import '../../../profiles/presentation/widgets/profile_text.dart';
import '../../../settings/presentation/setting_names.dart';
import '../../../settings/presentation/settings_controller.dart';
import '../connection_controller.dart';

/// What the next connection uses, and a way out when the core cannot run it.
class ServerPanel extends ConsumerWidget {
  const ServerPanel({super.key, required this.onChoose});

  /// Opens the profile list.
  final VoidCallback onChoose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final library =
        ref.watch(profilesControllerProvider).value ?? const ProfileLibrary();
    final selected = library.selected;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium!.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );

    if (selected.isEmpty) {
      final empty = library.profiles.isEmpty;
      return Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            Text(
              empty ? 'Add your first server' : 'No server selected',
              style: theme.textTheme.titleMedium,
            ),
            Text(
              empty
                  ? 'Paste a share link or a subscription address, or scan a '
                        'QR code.'
                  : 'Choose one from your list.',
              style: muted,
            ),
            const SizedBox(height: 8),
            FilledButton.tonal(
              onPressed: empty ? () => showAddSheet(context) : onChoose,
              child: Text(empty ? 'Add server' : 'Choose server'),
            ),
          ],
        ),
      );
    }

    final engine = ref.watch(
      settingsControllerProvider.select((s) => s.value?.engine),
    );
    final reason = engine == null ? null : library.unsupportedReason(engine);
    return Panel(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: onChoose,
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 16, 12, 16),
              child: Row(
                spacing: 12,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 2,
                      children: [
                        Text(
                          library.isGroup
                              ? '${selected.length} servers'
                              : selected.single.name,
                          style: theme.textTheme.titleMedium,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          library.isGroup
                              ? switch (library.group) {
                                  OutboundGroupType.urlTest =>
                                    'The fastest one is used',
                                  OutboundGroupType.selector =>
                                    'You choose the one in use',
                                  OutboundGroupType.loadBalance =>
                                    'Connections are spread over all',
                                }
                              : profileKind(selected.single),
                          style: muted,
                        ),
                      ],
                    ),
                  ),
                  if (!library.isGroup) DelayLabel(selected.single.delay),
                  Icon(
                    Icons.unfold_more,
                    color: theme.colorScheme.onSurfaceVariant,
                    semanticLabel: 'Change server',
                  ),
                ],
              ),
            ),
          ),
          if (reason != null)
            _Unsupported(reason: reason, engine: engine!, library: library),
        ],
      ),
    );
  }
}

class _Unsupported extends ConsumerWidget {
  const _Unsupported({
    required this.reason,
    required this.engine,
    required this.library,
  });

  final String reason;
  final CoreEngine engine;
  final ProfileLibrary library;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final other = engine == CoreEngine.xray
        ? CoreEngine.singbox
        : CoreEngine.xray;
    final otherWorks =
        library.unsupportedReason(other) == null &&
        (ref.watch(coreInfoProvider).value?[other].available ?? false);
    return ColoredBox(
      color: theme.colorScheme.errorContainer,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(20, 12, 12, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${engineName(engine)} cannot run this. $reason.',
              style: theme.textTheme.bodyMedium!.copyWith(
                color: theme.colorScheme.onErrorContainer,
              ),
            ),
            if (otherWorks)
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: theme.colorScheme.onErrorContainer,
                  padding: EdgeInsets.zero,
                ),
                onPressed: () => run(
                  () => ref
                      .read(settingsControllerProvider.notifier)
                      .change((s) => s.copyWith(engine: other)),
                ),
                child: Text('Use ${engineName(other)}'),
              )
            else
              const SizedBox(height: 4),
          ],
        ),
      ),
    );
  }
}

/// Offers to connect again after a setting changed.
class ReconnectBanner extends ConsumerWidget {
  const ReconnectBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final needed = ref.watch(
      connectionControllerProvider.select((c) => c.needsReconnect),
    );
    if (!needed) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsetsDirectional.only(bottom: 12),
      child: Panel(
        color: scheme.primaryContainer,
        padding: const EdgeInsetsDirectional.fromSTEB(20, 8, 8, 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                'Changes apply after a reconnect.',
                style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                  color: scheme.onPrimaryContainer,
                ),
              ),
            ),
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: scheme.onPrimaryContainer,
              ),
              onPressed: () =>
                  run(ref.read(connectionControllerProvider.notifier).connect),
              child: const Text('Reconnect'),
            ),
          ],
        ),
      ),
    );
  }
}
