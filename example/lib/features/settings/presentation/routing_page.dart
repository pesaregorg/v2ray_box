import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format.dart';
import '../../../core/v2ray_box_types.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/layout.dart';
import '../domain/app_settings.dart';
import 'rule_page.dart';
import 'settings_controller.dart';
import 'widgets/setting_rows.dart';

/// Regions that both cores have data for.
const _regions = {null: 'None', 'ir': 'Iran', 'cn': 'China', 'ru': 'Russia'};

/// Presets, custom rules and the data they need.
class RoutingPage extends ConsumerWidget {
  const RoutingPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings =
        ref.watch(settingsControllerProvider).value ?? const AppSettings();
    final routing = settings.options.routing;
    void change(RoutingOptions v) => run(
      () => ref
          .read(settingsControllerProvider.notifier)
          .changeOptions((o) => o.copyWith(routing: v)),
    );

    Future<void> edit(int? index) async {
      final rule = await openPage<RoutingRule>(
        context,
        RulePage(rule: index == null ? null : routing.rules[index]),
      );
      if (rule == null) return;
      final rules = [...routing.rules];
      index == null ? rules.add(rule) : rules[index] = rule;
      change(routing.copyWith(rules: rules));
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Routing')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsetsDirectional.all(gutterOf(context)),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: [
                  SettingSection(
                    title: 'Presets',
                    children: [
                      SwitchRow(
                        title: 'Local network goes direct',
                        subtitle: 'Printers, routers and shared folders',
                        value: routing.bypassLan,
                        onChanged: (v) =>
                            change(routing.copyWith(bypassLan: v)),
                      ),
                      ChoiceRow<String?>(
                        title: 'Region goes direct',
                        subtitle: 'Sites of one country skip the server',
                        values: _regions.keys.toList(),
                        name: (r) => _regions[r] ?? r!.toUpperCase(),
                        value: routing.directRegion,
                        onChanged: (v) =>
                            change(routing.copyWith(directRegion: v ?? '')),
                      ),
                      SwitchRow(
                        title: 'Block advertising',
                        value: routing.blockAds,
                        onChanged: (v) => change(routing.copyWith(blockAds: v)),
                      ),
                      SwitchRow(
                        title: 'Block QUIC',
                        subtitle:
                            'Browsers then use TCP, which some servers '
                            'carry better',
                        value: routing.blockQuic,
                        onChanged: (v) =>
                            change(routing.copyWith(blockQuic: v)),
                      ),
                    ],
                  ),
                  if (settings.engine == CoreEngine.xray)
                    _GeoData(needed: routing.needsGeoData),
                  SettingSection(
                    title: 'My rules',
                    description:
                        'The first rule that matches wins, before the '
                        'presets.',
                    children: [
                      for (final (i, rule) in routing.rules.indexed)
                        _RuleRow(
                          rule: rule,
                          onTap: () => edit(i),
                          onEnabled: (v) => change(
                            routing.copyWith(
                              rules: [...routing.rules]
                                ..[i] = _withEnabled(rule, v),
                            ),
                          ),
                          onDelete: () => change(
                            routing.copyWith(
                              rules: [...routing.rules]..removeAt(i),
                            ),
                          ),
                          onMoveUp: i == 0
                              ? null
                              : () => change(
                                  routing.copyWith(
                                    rules: [...routing.rules]
                                      ..removeAt(i)
                                      ..insert(i - 1, rule),
                                  ),
                                ),
                        ),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Padding(
                          padding: const EdgeInsetsDirectional.only(start: 8),
                          child: TextButton.icon(
                            onPressed: () => edit(null),
                            icon: const Icon(Icons.add),
                            label: const Text('Add rule'),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  static RoutingRule _withEnabled(RoutingRule rule, bool enabled) =>
      RoutingRule.fromJson({...rule.toJson(), 'enabled': enabled});
}

String targetName(RouteTarget target) => switch (target) {
  RouteTarget.proxy => 'Through the server',
  RouteTarget.direct => 'Direct',
  RouteTarget.block => 'Block',
};

class _RuleRow extends StatelessWidget {
  const _RuleRow({
    required this.rule,
    required this.onTap,
    required this.onEnabled,
    required this.onDelete,
    required this.onMoveUp,
  });

  final RoutingRule rule;
  final VoidCallback onTap;
  final ValueChanged<bool> onEnabled;
  final VoidCallback onDelete;
  final VoidCallback? onMoveUp;

  @override
  Widget build(BuildContext context) {
    final conditions = [
      ...rule.domains,
      ...rule.ips,
      for (final p in rule.ports) 'port $p',
      ?rule.network,
      ...rule.protocols,
    ].join(', ');
    return ListTile(
      contentPadding: const EdgeInsetsDirectional.only(start: 20, end: 4),
      onTap: onTap,
      title: Text(
        rule.name.isEmpty ? targetName(rule.target) : rule.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        rule.name.isEmpty
            ? conditions
            : '${targetName(rule.target)}: $conditions',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Switch(value: rule.enabled, onChanged: onEnabled),
          PopupMenuButton<VoidCallback>(
            tooltip: 'Actions',
            onSelected: (action) => action(),
            itemBuilder: (_) => [
              if (onMoveUp != null)
                PopupMenuItem(value: onMoveUp, child: const Text('Move up')),
              PopupMenuItem(value: onDelete, child: const Text('Delete')),
            ],
          ),
        ],
      ),
    );
  }
}

/// The files Xray reads for regions, advertising and `geosite:` rules.
/// sing-box downloads what it needs by itself.
class _GeoData extends ConsumerWidget {
  const _GeoData({required this.needed});

  final bool needed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(geoDataControllerProvider);
    final files = data.value ?? const [];
    final installed = files.isNotEmpty && files.every((f) => f.isInstalled);
    final size = files.fold(0, (sum, f) => sum + (f.size ?? 0));
    final theme = Theme.of(context);
    final urgent = needed && !installed && !data.isLoading;
    return Panel(
      color: urgent ? theme.colorScheme.errorContainer : null,
      padding: const EdgeInsetsDirectional.fromSTEB(20, 14, 12, 14),
      child: Row(
        spacing: 12,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Region data', style: theme.textTheme.titleMedium),
                Text(
                  installed
                      ? '${formatBytes(size)}, from '
                            '${formatDate(files.first.updatedAt!)}'
                      : needed
                      ? 'Xray needs it for these rules. Without it a '
                            'connection does not start.'
                      : 'Only needed for regions, advertising and geosite '
                            'rules.',
                  style: theme.textTheme.bodyMedium!.copyWith(
                    color: urgent
                        ? theme.colorScheme.onErrorContainer
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          FilledButton.tonal(
            onPressed: data.isLoading
                ? null
                : () => run(
                    ref.read(geoDataControllerProvider.notifier).download,
                  ),
            child: Text(
              data.isLoading && data.hasValue
                  ? 'Loading'
                  : installed
                  ? 'Update'
                  : 'Download',
            ),
          ),
        ],
      ),
    );
  }
}
