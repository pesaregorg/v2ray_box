import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/error_text.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/layout.dart';
import 'profiles_controller.dart';
import 'scan_page.dart';

/// Lets the user add servers, a subscription or a configuration.
Future<void> showAddSheet(BuildContext context) =>
    showSheet<void>(context, const AddSheet());

/// One field for everything: the app finds out what the text is.
class AddSheet extends ConsumerStatefulWidget {
  const AddSheet({super.key});

  @override
  ConsumerState<AddSheet> createState() => _AddSheetState();
}

class _AddSheetState extends ConsumerState<AddSheet> {
  final _controller = TextEditingController();
  String? _error;
  var _busy = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final message = await ref
          .read(profilesControllerProvider.notifier)
          .import(_controller.text);
      if (mounted) Navigator.pop(context);
      showMessage(message);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = describeError(e);
        });
      }
    }
  }

  Future<void> _paste() async {
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
    if (!mounted) return;
    if (text.trim().isEmpty) {
      setState(() => _error = 'The clipboard has no text.');
      return;
    }
    _controller.text = text;
    await _add();
  }

  Future<void> _scan() async {
    final text = await openPage<String>(context, const ScanPage());
    if (text == null || !mounted) return;
    _controller.text = text;
    await _add();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Add to your list', style: theme.textTheme.titleLarge),
        const SizedBox(height: 16),
        Text('Link or configuration', style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        TextField(
          controller: _controller,
          minLines: 3,
          maxLines: 6,
          autocorrect: false,
          enableSuggestions: false,
          keyboardType: TextInputType.multiline,
          onChanged: (_) {
            if (_error != null) setState(() => _error = null);
          },
          decoration: InputDecoration(
            helperText:
                'Share links, a subscription address, or the JSON of an Xray '
                'or sing-box configuration.',
            helperMaxLines: 3,
            errorText: _error,
            errorMaxLines: 4,
          ),
        ),
        const SizedBox(height: 16),
        ListenableBuilder(
          listenable: _controller,
          builder: (context, _) => FilledButton(
            onPressed: _busy || _controller.text.trim().isEmpty ? null : _add,
            child: Text(_busy ? 'Adding' : 'Add'),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          spacing: 12,
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _busy ? null : _paste,
                icon: const Icon(Icons.content_paste_outlined),
                label: const Text('Paste'),
              ),
            ),
            if (canScanQr)
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : _scan,
                  icon: const Icon(Icons.qr_code_scanner),
                  label: const Text('Scan'),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
