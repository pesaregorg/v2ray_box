import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/error_text.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/v2ray_box_types.dart';
import '../../../core/widgets/layout.dart';
import '../../connection/connection_providers.dart';
import '../../connection/presentation/connection_controller.dart';
import '../../profiles/presentation/config_page.dart';
import '../../settings/presentation/setting_names.dart';
import '../../settings/presentation/settings_controller.dart';
import '../../settings/presentation/widgets/setting_rows.dart';
import 'logs_page.dart';

/// What is inside: cores, features of this device, log and configurations.
class ToolsPage extends ConsumerWidget {
  const ToolsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final info = ref.watch(coreInfoProvider).value;
    final failure = ref.watch(startupProvider).value;
    final connected = ref.watch(
      connectionControllerProvider.select((c) => c.isConnected),
    );
    final gutter = gutterOf(context);
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: EdgeInsetsDirectional.fromSTEB(gutter, 0, gutter, gutter),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              const PageTitle('Tools'),
              SettingSection(
                title: 'Look inside',
                children: [
                  LinkRow(
                    title: 'Log',
                    subtitle: 'What the cores write, live',
                    onTap: () => openPage<void>(context, const LogsPage()),
                  ),
                  LinkRow(
                    title: 'Next configuration',
                    subtitle: 'The JSON for the selected server',
                    onTap: () => openPage<void>(context, const ConfigPage()),
                  ),
                  if (connected)
                    LinkRow(
                      title: 'Running configuration',
                      subtitle: 'The JSON of this connection',
                      onTap: () =>
                          openPage<void>(context, const _ActiveConfigPage()),
                    ),
                ],
              ),
              Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 14,
                  children: [
                    Text('Cores', style: theme.textTheme.titleMedium),
                    if (failure != null)
                      Text(
                        describeError(failure),
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    if (info != null)
                      for (final engine in CoreEngine.values)
                        _Core(engine, info[engine]),
                  ],
                ),
              ),
              if (info != null)
                Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 14,
                    children: [
                      Text(
                        'On this device',
                        style: theme.textTheme.titleMedium,
                      ),
                      for (final MapEntry(key: name, value: text)
                          in _capabilities.entries)
                        _Fact(text, available: info.supports(name)),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  static const _capabilities = {
    PlatformCapability.vpn: 'VPN for the whole device',
    PlatformCapability.proxy: 'Local proxy without a VPN',
    PlatformCapability.perApp: 'Choice of apps',
    PlatformCapability.systemProxy: 'System proxy',
    PlatformCapability.auxXray: 'Delay tests with Xray',
    PlatformCapability.auxSingbox: 'Delay tests with sing-box',
  };
}

class _Core extends StatelessWidget {
  const _Core(this.engine, this.status);

  final CoreEngine engine;
  final CoreStatus status;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(
          engineName(engine),
          style: Theme.of(context).textTheme.bodyLarge,
        ),
      ),
      Text(
        status.available ? status.version ?? 'Available' : 'Not bundled',
        style: Theme.of(context).textTheme.titleSmall!.copyWith(
          fontFeatures: tabularFigures,
          color: status.available
              ? null
              : Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    ],
  );
}

class _Fact extends StatelessWidget {
  const _Fact(this.text, {required this.available});

  final String text;
  final bool available;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      children: [
        Expanded(
          child: Text(text, style: TextStyle(color: available ? null : muted)),
        ),
        Icon(
          available ? Icons.check : Icons.remove,
          size: 20,
          color: available ? SignalColors.of(context).good : muted,
          semanticLabel: available ? 'available' : 'not available',
        ),
      ],
    );
  }
}

class _ActiveConfigPage extends ConsumerWidget {
  const _ActiveConfigPage();

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text('Running configuration')),
    body: SafeArea(
      child: FutureBuilder(
        future: ref.watch(connectionRepositoryProvider).activeConfig(),
        builder: (context, snapshot) => switch (snapshot.data) {
          null => const SizedBox.shrink(),
          '' => const EmptyState(
            icon: Icons.data_object,
            title: 'Nothing is running',
            text: 'Connect first.',
          ),
          final config => CodeView(prettyJson(config)),
        },
      ),
    ),
  );
}
