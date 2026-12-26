import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/layout.dart';
import '../../../core/widgets/qr_view.dart';

/// Shows [link] as a QR code and offers to copy or send it.
Future<void> showShareSheet(BuildContext context, String name, String link) =>
    showSheet<void>(context, _ShareSheet(name, link));

class _ShareSheet extends StatelessWidget {
  const _ShareSheet(this.name, this.link);

  final String name;
  final String link;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(name, style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 4),
      Text(
        'Anyone with this code can use the server.',
        style: Theme.of(context).textTheme.bodyMedium!.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      const SizedBox(height: 16),
      Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 300),
          child: QrView(link, label: 'QR code of $name'),
        ),
      ),
      const SizedBox(height: 16),
      Text(
        link,
        style: monospace,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      const SizedBox(height: 16),
      Row(
        spacing: 12,
        children: [
          Expanded(
            child: FilledButton(
              onPressed: () => copyText(link, 'Link'),
              child: const Text('Copy link'),
            ),
          ),
          Expanded(
            child: Builder(
              builder: (context) => OutlinedButton(
                onPressed: () => run(() => _send(context)),
                child: const Text('Send'),
              ),
            ),
          ),
        ],
      ),
    ],
  );

  Future<void> _send(BuildContext context) async {
    // An iPad and a Mac show the system sheet next to the button.
    final box = context.findRenderObject()! as RenderBox;
    await SharePlus.instance.share(
      ShareParams(
        text: link,
        sharePositionOrigin: box.localToGlobal(Offset.zero) & box.size,
      ),
    );
  }
}
