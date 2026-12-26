import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/format.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/feedback.dart';
import '../../domain/saved_subscription.dart';
import '../profiles_controller.dart';

/// Title, usage and expiry of a subscription, above its servers.
class SubscriptionHeader extends ConsumerStatefulWidget {
  const SubscriptionHeader({
    super.key,
    required this.subscription,
    required this.count,
    required this.collapsed,
    required this.onToggle,
  });

  final SavedSubscription subscription;
  final int count;
  final bool collapsed;
  final VoidCallback onToggle;

  @override
  ConsumerState<SubscriptionHeader> createState() => _SubscriptionHeaderState();
}

class _SubscriptionHeaderState extends ConsumerState<SubscriptionHeader> {
  var _updating = false;

  ProfilesController get _profiles =>
      ref.read(profilesControllerProvider.notifier);

  Future<void> _update() async {
    setState(() => _updating = true);
    final ok = await run(
      () => _profiles.refreshSubscription(widget.subscription.id),
    );
    if (ok) showMessage('${widget.subscription.title} updated');
    if (mounted) setState(() => _updating = false);
  }

  Future<void> _rename() async {
    final s = widget.subscription;
    final title = await askText(
      context,
      title: 'Name',
      value: s.title,
      validate: (v) => v.isEmpty ? 'Enter a name.' : null,
    );
    if (title != null) {
      await run(
        () => _profiles.change((l) => l.renameSubscription(s.id, title)),
      );
    }
  }

  Future<void> _remove() async {
    final s = widget.subscription;
    if (await confirm(
      context,
      title: 'Remove ${s.title}?',
      text: 'Its servers are removed from the list too.',
      action: 'Remove',
    )) {
      await run(() => _profiles.change((l) => l.removeSubscription(s.id)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.subscription;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final colors = SignalColors.of(context);
    final now = DateTime.now();
    final days = s.daysLeft(now);
    final usage = s.usage;
    final muted = theme.textTheme.bodySmall!.copyWith(
      color: scheme.onSurfaceVariant,
    );
    return Padding(
      padding: const EdgeInsetsDirectional.only(top: 20, bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: InkWell(
                  borderRadius: Corners.field,
                  onTap: widget.onToggle,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Row(
                      spacing: 4,
                      children: [
                        Icon(
                          widget.collapsed
                              ? Icons.expand_more
                              : Icons.expand_less,
                          semanticLabel: widget.collapsed
                              ? 'Show servers'
                              : 'Hide servers',
                          color: scheme.onSurfaceVariant,
                        ),
                        Flexible(
                          child: Text(
                            s.title,
                            style: theme.textTheme.titleMedium,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text('${widget.count}', style: muted),
                      ],
                    ),
                  ),
                ),
              ),
              if (_updating)
                const SizedBox.square(
                  dimension: 48,
                  child: Center(
                    child: SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        semanticsLabel: 'Updating',
                      ),
                    ),
                  ),
                )
              else
                IconButton(
                  tooltip: 'Update ${s.title}',
                  onPressed: _update,
                  icon: const Icon(Icons.refresh),
                ),
              PopupMenuButton<VoidCallback>(
                tooltip: 'Actions for ${s.title}',
                onSelected: (action) => action(),
                itemBuilder: (_) => [
                  PopupMenuItem(value: _rename, child: const Text('Rename')),
                  PopupMenuItem(
                    value: () => copyText(s.url, 'Address'),
                    child: const Text('Copy address'),
                  ),
                  if (s.webPageUrl case final page?)
                    PopupMenuItem(
                      value: () => copyText(page, 'Account page'),
                      child: const Text('Copy account page'),
                    ),
                  PopupMenuItem(value: _remove, child: const Text('Remove')),
                ],
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 6,
              children: [
                if (usage != null)
                  ClipRRect(
                    borderRadius: const BorderRadius.all(Radius.circular(3)),
                    child: LinearProgressIndicator(
                      value: usage,
                      minHeight: 6,
                      semanticsLabel: 'Used traffic',
                      backgroundColor: scheme.surfaceContainerHighest,
                      color: usage < 0.8
                          ? scheme.primary
                          : usage < 0.95
                          ? colors.fair
                          : colors.poor,
                    ),
                  ),
                Wrap(
                  spacing: 16,
                  runSpacing: 2,
                  children: [
                    if (s.total != null)
                      Text(
                        '${formatBytes(s.used)} of ${formatBytes(s.total!)} '
                        'used',
                        style: muted,
                      )
                    else if (s.used > 0)
                      Text('${formatBytes(s.used)} used', style: muted),
                    if (days != null)
                      Text(
                        switch (days) {
                          < 0 => 'Ended ${formatDate(s.expire!)}',
                          0 => 'Ends today',
                          1 => '1 day left',
                          _ => '$days days left',
                        },
                        style: muted.copyWith(
                          color: days < 3 ? colors.poor : null,
                          fontWeight: days < 3 ? FontWeight.w600 : null,
                        ),
                      ),
                    if (s.updatedAt case final at?)
                      Text('Updated ${formatAgo(at, now)}', style: muted),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
