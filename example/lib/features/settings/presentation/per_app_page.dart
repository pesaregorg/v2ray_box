import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/error_text.dart';
import '../../../core/v2ray_box_types.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/layout.dart';
import '../domain/app_settings.dart';
import 'settings_controller.dart';

/// Chooses the apps that use the tunnel, or the ones that do not.
class PerAppPage extends ConsumerStatefulWidget {
  const PerAppPage({super.key});

  @override
  ConsumerState<PerAppPage> createState() => _PerAppPageState();
}

class _PerAppPageState extends ConsumerState<PerAppPage> {
  var _search = '';
  var _system = false;

  @override
  Widget build(BuildContext context) {
    final settings =
        ref.watch(perAppControllerProvider).value ?? const PerAppSettings();
    final apps = ref.watch(installedAppsProvider);
    final controller = ref.read(perAppControllerProvider.notifier);
    final chosen = settings.packages;
    final theme = Theme.of(context);
    final gutter = gutterOf(context);
    final off = settings.mode == PerAppProxyMode.off;

    bool shown(AppInfo app) =>
        // A chosen system app stays visible.
        (_system || !app.isSystemApp || chosen.contains(app.packageName)) &&
        (app.name.toLowerCase().contains(_search) ||
            app.packageName.toLowerCase().contains(_search));

    return Scaffold(
      appBar: AppBar(title: const Text('Apps')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: EdgeInsetsDirectional.fromSTEB(
                    gutter,
                    8,
                    gutter,
                    12,
                  ),
                  child: SegmentedButton<PerAppProxyMode>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(
                        value: PerAppProxyMode.off,
                        label: Text('All apps'),
                      ),
                      ButtonSegment(
                        value: PerAppProxyMode.include,
                        label: Text('Only chosen'),
                      ),
                      ButtonSegment(
                        value: PerAppProxyMode.exclude,
                        label: Text('All but'),
                      ),
                    ],
                    selected: {settings.mode},
                    onSelectionChanged: (s) => run(
                      () => controller.change((p) => p.withMode(s.single)),
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsetsDirectional.symmetric(horizontal: gutter),
                  child: Text(
                    switch (settings.mode) {
                      PerAppProxyMode.off => 'Every app uses the tunnel.',
                      PerAppProxyMode.include when chosen.isEmpty =>
                        'Nothing is chosen, so every app uses the tunnel.',
                      PerAppProxyMode.include when chosen.length == 1 =>
                        'Only one app uses the tunnel.',
                      PerAppProxyMode.include =>
                        'Only ${chosen.length} apps use the tunnel.',
                      PerAppProxyMode.exclude when chosen.length == 1 =>
                        'One app goes around the tunnel.',
                      PerAppProxyMode.exclude =>
                        '${chosen.length} apps go around the tunnel.',
                    },
                    style: theme.textTheme.bodyMedium!.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                if (!off) ...[
                  Padding(
                    padding: EdgeInsetsDirectional.fromSTEB(
                      gutter,
                      16,
                      gutter - 8,
                      4,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            autocorrect: false,
                            onChanged: (v) => setState(
                              () => _search = v.trim().toLowerCase(),
                            ),
                            decoration: const InputDecoration(
                              labelText: 'Search',
                              prefixIcon: Icon(Icons.search),
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        IconButton(
                          tooltip: 'Show system apps',
                          isSelected: _system,
                          onPressed: () => setState(() => _system = !_system),
                          icon: const Icon(
                            Icons.settings_applications_outlined,
                          ),
                          selectedIcon: const Icon(Icons.settings_applications),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: switch (apps) {
                      AsyncData(:final value) => _list(
                        value.where(shown).toList(),
                        chosen,
                        (package) => run(
                          () => controller.change((p) => p.toggled(package)),
                        ),
                      ),
                      AsyncError(:final error) => EmptyState(
                        icon: Icons.error_outline,
                        title: 'The list is not available',
                        text: describeError(error),
                      ),
                      _ => const Center(
                        child: CircularProgressIndicator(
                          semanticsLabel: 'Loading apps',
                        ),
                      ),
                    },
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _list(
    List<AppInfo> apps,
    Set<String> chosen,
    void Function(String package) toggle,
  ) => apps.isEmpty
      ? const EmptyState(
          icon: Icons.search_off,
          title: 'No app found',
          text: 'Try another name, or show the system apps.',
        )
      : ListView.builder(
          itemCount: apps.length,
          itemBuilder: (context, i) {
            final app = apps[i];
            return CheckboxListTile(
              contentPadding: EdgeInsetsDirectional.symmetric(
                horizontal: gutterOf(context),
              ),
              secondary: _AppIcon(app.packageName),
              title: Text(
                app.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                app.packageName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              value: chosen.contains(app.packageName),
              onChanged: (_) => toggle(app.packageName),
            );
          },
        );
}

/// Icons are read one by one as their rows come into view.
class _AppIcon extends ConsumerWidget {
  const _AppIcon(this.package);

  final String package;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final png = ref.watch(appIconProvider(package)).value;
    return SizedBox.square(
      dimension: 40,
      child: png == null
          ? Icon(
              Icons.android,
              color: Theme.of(context).colorScheme.outlineVariant,
            )
          : Image.memory(
              base64Decode(png),
              cacheWidth: 120,
              gaplessPlayback: true,
              excludeFromSemantics: true,
            ),
    );
  }
}
