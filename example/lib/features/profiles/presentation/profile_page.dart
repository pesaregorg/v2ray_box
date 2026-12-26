import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/v2ray_box_types.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/layout.dart';
import '../../settings/presentation/setting_names.dart';
import '../domain/profile_library.dart';
import '../domain/saved_profile.dart';
import 'config_editor.dart';
import 'config_page.dart';
import 'profiles_controller.dart';
import 'share_sheet.dart';
import 'widgets/profile_text.dart';
import 'widgets/profile_tile.dart';

/// Everything about one entry.
class ProfilePage extends ConsumerWidget {
  const ProfilePage(this.id, {super.key});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final library = ref.watch(profilesControllerProvider).value;
    final entry = library?.find(id);
    // Deleted, or gone with a subscription update.
    if (library == null || entry == null) return const Scaffold();
    final link = entry is ServerEntry ? entry.link : null;
    return Scaffold(
      appBar: AppBar(
        title: Text(entry.name),
        actions: [
          if (link != null)
            IconButton(
              tooltip: 'Share',
              onPressed: () => showShareSheet(context, entry.name, link),
              icon: const Icon(Icons.qr_code_2),
            ),
          IconButton(
            tooltip: 'Rename',
            onPressed: () => renameProfile(context, ref, entry),
            icon: const Icon(Icons.edit_outlined),
          ),
          IconButton(
            tooltip: 'Delete',
            onPressed: () async {
              if (await deleteProfile(context, ref, entry) && context.mounted) {
                Navigator.pop(context);
              }
            },
            icon: const Icon(Icons.delete_outline),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: switch (entry) {
          final ConfigEntry config => ConfigEditor(config),
          final ServerEntry server => _ServerDetails(library, server),
        },
      ),
    );
  }
}

class _ServerDetails extends ConsumerWidget {
  const _ServerDetails(this.library, this.entry);

  final ProfileLibrary library;
  final ServerEntry entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = entry.profile;
    final via = library.find(entry.detourId);
    final facts = [
      ('Protocol', p.protocol.displayName),
      ('Address', '${p.address}:${p.port}'),
      if (p.transport.type != TransportType.tcp)
        ('Transport', transportName(p.transport.type)),
      if (p.transport.path case final path? when path.isNotEmpty)
        ('Path', path),
      if (p.transport.host case final host? when host.isNotEmpty)
        ('Host', host),
      if (p.tls.security != TlsSecurity.none)
        ('Security', securityName(p.tls.security)),
      if (p.tls.serverName case final sni? when sni.isNotEmpty)
        ('Server name', sni),
      if (p.tls.fingerprint case final fp? when fp.isNotEmpty)
        ('Fingerprint', fp),
      if (p.options[ProfileOption.flow] case final flow? when flow.isNotEmpty)
        ('Flow', flow),
    ];
    return ListView(
      padding: EdgeInsetsDirectional.all(gutterOf(context)),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                _DelayPanel(entry),
                Panel(
                  child: Column(
                    spacing: 10,
                    children: [
                      for (final (label, value) in facts) _Fact(label, value),
                    ],
                  ),
                ),
                Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 12,
                    children: [
                      Text(
                        'Cores',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      for (final engine in CoreEngine.values)
                        _CoreRow(engine, entry.unsupportedReason(engine)),
                    ],
                  ),
                ),
                Panel(
                  padding: const EdgeInsetsDirectional.symmetric(vertical: 8),
                  child: Column(
                    children: [
                      ListTile(
                        contentPadding: const EdgeInsetsDirectional.symmetric(
                          horizontal: 20,
                        ),
                        title: const Text('Connect through'),
                        subtitle: Text(
                          via == null
                              ? 'Directly, no chain'
                              : 'This server is reached through ${via.name}',
                        ),
                        trailing: const Icon(Icons.unfold_more),
                        onTap: () => _chooseDetour(context, ref),
                      ),
                      ListTile(
                        contentPadding: const EdgeInsetsDirectional.symmetric(
                          horizontal: 20,
                        ),
                        title: const Text('Core configuration'),
                        subtitle: const Text('What a connection would run'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => openPage<void>(
                          context,
                          ConfigPage(entryId: entry.id),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _chooseDetour(BuildContext context, WidgetRef ref) async {
    final controller = ref.read(profilesControllerProvider.notifier);
    final others = [
      for (final p in library.profiles)
        if (p is ServerEntry && p.id != entry.id) p,
    ];
    // An empty id stands for "no chain"; null is a dismissed sheet.
    final id = await showSheet<String>(
      context,
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Connect through',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          for (final (value, name) in [
            ('', 'Directly, no chain'),
            for (final p in others) (p.id, p.name),
          ])
            Builder(
              builder: (context) => ListTile(
                contentPadding: EdgeInsetsDirectional.zero,
                leading: Icon(
                  value == (entry.detourId ?? '')
                      ? Icons.check_circle
                      : Icons.circle_outlined,
                ),
                title: Text(name),
                onTap: () => Navigator.pop(context, value),
              ),
            ),
        ],
      ),
    );
    if (id != null) {
      await run(
        () => controller.change(
          (l) => l.replace(entry.withDetour(id.isEmpty ? null : id)),
        ),
      );
    }
  }
}

class _DelayPanel extends ConsumerWidget {
  const _DelayPanel(this.entry);

  final ServerEntry entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final test = ref.watch(delayTestControllerProvider);
    final delay = test.live[entry.id] ?? entry.delay;
    final pending = test.pending.contains(entry.id);
    final theme = Theme.of(context);
    void start(PingMode mode) => run(
      () => ref.read(delayTestControllerProvider.notifier).run([entry], mode),
    );
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Delay', style: theme.textTheme.titleMedium),
              ),
              Text(
                pending
                    ? 'Testing'
                    : switch (delay) {
                        null => 'Not tested',
                        < 0 => 'No reply',
                        _ => '$delay ms',
                      },
                style: theme.textTheme.titleLarge!.copyWith(
                  color: delay == null || pending
                      ? theme.colorScheme.onSurfaceVariant
                      : SignalColors.of(context).forDelay(delay),
                ),
              ),
            ],
          ),
          Row(
            spacing: 12,
            children: [
              Expanded(
                child: FilledButton.tonal(
                  onPressed: test.isRunning ? null : () => start(PingMode.real),
                  child: const Text('Through proxy'),
                ),
              ),
              Expanded(
                child: OutlinedButton(
                  onPressed: test.isRunning ? null : () => start(PingMode.tcp),
                  child: const Text('TCP connect'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 110,
          child: Text(
            label,
            style: theme.textTheme.bodyMedium!.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Expanded(child: SelectableText(value)),
      ],
    );
  }
}

class _CoreRow extends StatelessWidget {
  const _CoreRow(this.engine, this.reason);

  final CoreEngine engine;
  final String? reason;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final works = reason == null;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 12,
      children: [
        Icon(
          works ? Icons.check : Icons.close,
          size: 20,
          color: works
              ? SignalColors.of(context).good
              : theme.colorScheme.onSurfaceVariant,
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(engineName(engine), style: theme.textTheme.titleSmall),
              Text(
                reason ?? 'Can run this server',
                style: theme.textTheme.bodySmall!.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
