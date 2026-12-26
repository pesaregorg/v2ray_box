import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../error_text.dart';

/// The app's messenger, so that a message survives the page that caused it.
final messengerKey = GlobalKey<ScaffoldMessengerState>();

void showMessage(String text) => messengerKey.currentState
  ?..hideCurrentSnackBar()
  ..showSnackBar(
    SnackBar(
      content: Text(text, maxLines: 6, overflow: TextOverflow.ellipsis),
      // A core explains itself at length.
      duration: Duration(seconds: 4 + text.length ~/ 40),
    ),
  );

/// Runs [action] for a button and shows its failure as a message. True when it
/// succeeded.
Future<bool> run(Future<void> Function() action) async {
  try {
    await action();
    return true;
  } catch (e) {
    showMessage(describeError(e));
    return false;
  }
}

/// Copies [text] and says so; [what] starts the sentence: `Link copied`.
Future<void> copyText(String text, String what) async {
  await Clipboard.setData(ClipboardData(text: text));
  showMessage('$what copied');
}

/// Asks before something that cannot be undone.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String text,
  required String action,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

/// Asks for one line of text. Null when cancelled.
Future<String?> askText(
  BuildContext context, {
  required String title,
  String value = '',
  String? helper,
  TextInputType? keyboard,
  String? Function(String value)? validate,
}) => showDialog<String>(
  context: context,
  builder: (context) => _TextDialog(title, value, helper, keyboard, validate),
);

class _TextDialog extends StatefulWidget {
  const _TextDialog(
    this.title,
    this.value,
    this.helper,
    this.keyboard,
    this.validate,
  );

  final String title;
  final String value;
  final String? helper;
  final TextInputType? keyboard;
  final String? Function(String value)? validate;

  @override
  State<_TextDialog> createState() => _TextDialogState();
}

class _TextDialogState extends State<_TextDialog> {
  late final _controller = TextEditingController(text: widget.value);
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _controller.text.trim();
    final error = widget.validate?.call(value);
    if (error == null) {
      Navigator.pop(context, value);
    } else {
      setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: SizedBox(
      width: 400,
      child: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: widget.keyboard,
        autocorrect: false,
        decoration: InputDecoration(
          helperText: widget.helper,
          helperMaxLines: 4,
          errorText: _error,
          errorMaxLines: 3,
        ),
        onSubmitted: (_) => _submit(),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _submit, child: const Text('Save')),
    ],
  );
}
