import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/format.dart';
import '../../../../core/v2ray_box_types.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/feedback.dart';
import '../../../../core/widgets/layout.dart';
import '../connection_controller.dart';

/// Traffic of this connection and of all connections.
class TrafficPanel extends ConsumerWidget {
  const TrafficPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final connected = ref.watch(
      connectionControllerProvider.select((c) => c.isConnected),
    );
    final session = ref.watch(speedControllerProvider).latest;
    final total =
        ref.watch(totalTrafficControllerProvider).value ?? const TotalTraffic();
    final theme = Theme.of(context);
    return Panel(
      padding: const EdgeInsetsDirectional.fromSTEB(20, 8, 8, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Traffic', style: theme.textTheme.titleMedium),
              ),
              TextButton(
                onPressed: total.total == 0 ? null : () => _reset(context, ref),
                child: const Text('Reset'),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 12),
            child: Table(
              defaultVerticalAlignment: TableCellVerticalAlignment.middle,
              columnWidths: const {0: FlexColumnWidth(1.4)},
              children: [
                _row(context, '', 'Download', 'Upload', header: true),
                if (connected)
                  _row(
                    context,
                    'This connection',
                    formatBytes(session.downlinkTotal),
                    formatBytes(session.uplinkTotal),
                  ),
                _row(
                  context,
                  'All together',
                  formatBytes(total.download),
                  formatBytes(total.upload),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static TableRow _row(
    BuildContext context,
    String label,
    String down,
    String up, {
    bool header = false,
  }) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium!.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final number = header
        ? theme.textTheme.bodySmall!.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          )
        : theme.textTheme.titleSmall!.copyWith(fontFeatures: tabularFigures);
    return TableRow(
      children: [
        Padding(
          padding: EdgeInsetsDirectional.symmetric(vertical: header ? 0 : 6),
          child: Text(label, style: muted),
        ),
        Text(down, style: number, textAlign: TextAlign.end),
        Text(up, style: number, textAlign: TextAlign.end),
      ],
    );
  }

  static Future<void> _reset(BuildContext context, WidgetRef ref) async {
    final controller = ref.read(totalTrafficControllerProvider.notifier);
    if (await confirm(
      context,
      title: 'Reset the total?',
      text: 'The traffic counted so far goes back to zero.',
      action: 'Reset',
    )) {
      await run(controller.reset);
    }
  }
}
