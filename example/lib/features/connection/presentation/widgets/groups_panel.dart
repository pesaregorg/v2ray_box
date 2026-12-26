import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/v2ray_box_types.dart';
import '../../../../core/widgets/feedback.dart';
import '../../../../core/widgets/layout.dart';
import '../../../profiles/presentation/widgets/profile_text.dart';
import '../connection_controller.dart';

/// The members of a running sing-box group: which one is in use, their delays,
/// and the choice where the group leaves it to the user.
class GroupPanel extends ConsumerStatefulWidget {
  const GroupPanel(this.group, {super.key});

  final OutboundGroup group;

  @override
  ConsumerState<GroupPanel> createState() => _GroupPanelState();
}

class _GroupPanelState extends ConsumerState<GroupPanel> {
  var _testing = false;

  Future<void> _test() async {
    setState(() => _testing = true);
    await run(
      () => ref.read(groupsControllerProvider.notifier).test(widget.group.tag),
    );
    if (mounted) setState(() => _testing = false);
  }

  @override
  Widget build(BuildContext context) {
    final group = widget.group;
    final theme = Theme.of(context);
    return Panel(
      padding: const EdgeInsetsDirectional.only(top: 8, bottom: 8),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 20, end: 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    group.isSelectable ? 'Choose a server' : 'Fastest server',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                TextButton(
                  onPressed: _testing ? null : _test,
                  child: Text(_testing ? 'Testing' : 'Test all'),
                ),
              ],
            ),
          ),
          for (final item in group.items)
            _Member(
              item: item,
              selected: item.tag == group.selected,
              onTap: group.isSelectable && item.tag != group.selected
                  ? () => run(
                      () => ref
                          .read(groupsControllerProvider.notifier)
                          .select(group.tag, item.tag),
                    )
                  : null,
              testing: _testing,
            ),
        ],
      ),
    );
  }
}

class _Member extends StatelessWidget {
  const _Member({
    required this.item,
    required this.selected,
    required this.onTap,
    required this.testing,
  });

  final OutboundGroupItem item;
  final bool selected;
  final VoidCallback? onTap;
  final bool testing;

  @override
  Widget build(BuildContext context) => ListTile(
    onTap: onTap,
    selected: selected,
    contentPadding: const EdgeInsetsDirectional.only(start: 20, end: 20),
    leading: Icon(
      selected ? Icons.check_circle : Icons.circle_outlined,
      semanticLabel: selected ? 'In use' : null,
    ),
    title: Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis),
    trailing: DelayLabel(item.delay < 0 ? null : item.delay, pending: testing),
  );
}
