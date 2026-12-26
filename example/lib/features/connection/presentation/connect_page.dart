import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/layout.dart';
import 'connection_controller.dart';
import 'widgets/engine_panel.dart';
import 'widgets/groups_panel.dart';
import 'widgets/server_panel.dart';
import 'widgets/status_panel.dart';
import 'widgets/traffic_panel.dart';

/// The first screen: the state of the connection and what it runs on.
class ConnectPage extends ConsumerWidget {
  const ConnectPage({super.key, required this.onChooseServer});

  /// Opens the profile list.
  final VoidCallback onChooseServer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groups = ref.watch(groupsControllerProvider).value ?? const [];
    final gutter = gutterOf(context);
    final status = [
      const ReconnectBanner(),
      const StatusPanel(),
      for (final group in groups) ...[
        const SizedBox(height: 12),
        GroupPanel(group),
      ],
    ];
    final details = [
      ServerPanel(onChoose: onChooseServer),
      const SizedBox(height: 12),
      const EnginePanel(),
      const SizedBox(height: 12),
      const TrafficPanel(),
    ];
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: EdgeInsetsDirectional.all(gutter),
        child: Center(
          child: constraints.maxWidth < wideLayout - 200
              ? ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ...status,
                      const SizedBox(height: 12),
                      ...details,
                    ],
                  ),
                )
              : ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1120),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 16,
                    children: [
                      Expanded(
                        flex: 3,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: status,
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: details,
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}
