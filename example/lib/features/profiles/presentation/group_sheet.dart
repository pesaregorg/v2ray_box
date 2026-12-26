import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/v2ray_box_types.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/layout.dart';
import '../../connection/presentation/connection_controller.dart';
import '../../settings/presentation/setting_names.dart';
import '../../settings/presentation/settings_controller.dart';
import '../domain/profile_library.dart';

/// Asks how the core picks among the entries [ids] and selects them as a
/// group. True when a choice was made.
Future<bool> showGroupSheet(BuildContext context, List<String> ids) async =>
    await showSheet<bool>(context, _GroupSheet(ids)) ?? false;

class _GroupSheet extends ConsumerWidget {
  const _GroupSheet(this.ids);

  final List<String> ids;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final engine =
        ref.watch(settingsControllerProvider).value?.engine ?? CoreEngine.xray;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Use ${ids.length} servers together',
          style: theme.textTheme.titleLarge,
        ),
        const SizedBox(height: 4),
        Text(
          'How should ${engineName(engine)} pick one?',
          style: theme.textTheme.bodyMedium!.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        for (final (group, icon, explanation) in const [
          (
            OutboundGroupType.urlTest,
            Icons.bolt_outlined,
            'Tests all of them regularly and uses the fastest.',
          ),
          (
            OutboundGroupType.selector,
            Icons.touch_app_outlined,
            'You switch between them while connected.',
          ),
          (
            OutboundGroupType.loadBalance,
            Icons.call_split_outlined,
            'New connections go to a different one each time.',
          ),
        ])
          ListTile(
            contentPadding: EdgeInsetsDirectional.zero,
            leading: Icon(icon),
            enabled: groupUnsupportedReason(group, engine) == null,
            title: Text(groupName(group)),
            subtitle: Text(
              groupUnsupportedReason(group, engine) ?? explanation,
            ),
            onTap: () {
              Navigator.pop(context, true);
              run(
                () => ref
                    .read(connectionControllerProvider.notifier)
                    .select(ids, group),
              );
            },
          ),
      ],
    );
  }
}
