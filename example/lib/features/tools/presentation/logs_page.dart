import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/error_text.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/v2ray_box_types.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/layout.dart';
import '../domain/log_line.dart';
import 'logs_controller.dart';

/// The live log, newest line at the bottom.
class LogsPage extends ConsumerStatefulWidget {
  const LogsPage({super.key});

  @override
  ConsumerState<LogsPage> createState() => _LogsPageState();
}

class _LogsPageState extends ConsumerState<LogsPage> {
  var _least = LogLevel.debug;

  @override
  Widget build(BuildContext context) {
    final log = ref.watch(logsControllerProvider);
    final lines = [
      for (final line in log.value ?? const <LogLine>[])
        if (line.level.index >= _least.index) line,
    ];
    final hidden = lines.isEmpty && (log.value?.isNotEmpty ?? false);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Log'),
        actions: [
          IconButton(
            tooltip: 'Copy',
            onPressed: lines.isEmpty
                ? null
                : () => copyText(
                    lines.map((l) => l.text).join('\n'),
                    lines.length == 1 ? '1 line' : '${lines.length} lines',
                  ),
            icon: const Icon(Icons.copy_outlined),
          ),
          IconButton(
            tooltip: 'Clear',
            onPressed: () =>
                run(ref.read(logsControllerProvider.notifier).clear),
            icon: const Icon(Icons.delete_sweep_outlined),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsetsDirectional.symmetric(
                horizontal: gutterOf(context),
                vertical: 8,
              ),
              child: SegmentedButton<LogLevel>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: LogLevel.debug, label: Text('All')),
                  ButtonSegment(value: LogLevel.info, label: Text('Info')),
                  ButtonSegment(value: LogLevel.warning, label: Text('Warn')),
                  ButtonSegment(value: LogLevel.error, label: Text('Error')),
                ],
                selected: {_least},
                onSelectionChanged: (s) => setState(() => _least = s.single),
              ),
            ),
            Expanded(
              child: log.hasError || lines.isEmpty && !log.isLoading
                  ? EmptyState(
                      icon: Icons.notes_outlined,
                      title: log.hasError
                          ? 'The log is not available'
                          : hidden
                          ? 'Nothing at this level'
                          : 'Nothing here',
                      text: log.hasError
                          ? describeError(log.error!)
                          : hidden
                          ? 'The log has other lines.'
                          : 'Lines appear while the core runs. Settings, '
                                'Core log decides how much it writes.',
                    )
                  : _Lines(lines),
            ),
          ],
        ),
      ),
    );
  }
}

class _Lines extends StatelessWidget {
  const _Lines(this.lines);

  final List<LogLine> lines;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = SignalColors.of(context);
    return Directionality(
      textDirection: TextDirection.ltr,
      child: SelectionArea(
        // Built from the end: the view stays at the newest line until the user
        // scrolls up, and keeps its place then.
        child: ListView.builder(
          reverse: true,
          padding: EdgeInsetsDirectional.symmetric(
            horizontal: gutterOf(context),
            vertical: 8,
          ),
          itemCount: lines.length,
          itemBuilder: (context, i) {
            final line = lines[lines.length - 1 - i];
            return Padding(
              padding: const EdgeInsetsDirectional.symmetric(vertical: 3),
              child: Text(
                line.text,
                style: monospace.copyWith(
                  color: switch (line.level) {
                    LogLevel.error => colors.poor,
                    LogLevel.warning => colors.fair,
                    LogLevel.debug => scheme.onSurfaceVariant,
                    _ => scheme.onSurface,
                  },
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
