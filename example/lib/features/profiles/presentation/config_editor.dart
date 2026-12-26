import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/layout.dart';
import '../domain/import_content.dart';
import '../domain/saved_profile.dart';
import '../profiles_providers.dart';
import 'profiles_controller.dart';

/// Edits a complete core configuration.
class ConfigEditor extends ConsumerStatefulWidget {
  const ConfigEditor(this.entry, {super.key});

  final ConfigEntry entry;

  @override
  ConsumerState<ConfigEditor> createState() => _ConfigEditorState();
}

class _ConfigEditorState extends ConsumerState<ConfigEditor> {
  late final _controller = TextEditingController(text: widget.entry.config);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    final problem = await ref
        .read(profilesRepositoryProvider)
        .checkConfig(_controller.text);
    showMessage(problem.isEmpty ? 'The core accepts it' : problem);
  }

  Future<void> _save() async {
    // Throws for the user when it is no longer a configuration.
    final content = parseImport(_controller.text);
    if (content is! ImportedConfig) {
      throw const FormatException('This is not a core configuration.');
    }
    await ref
        .read(profilesControllerProvider.notifier)
        .change(
          (l) => l.replace(
            ConfigEntry(
              id: widget.entry.id,
              name: widget.entry.name,
              config: _controller.text,
            ),
          ),
        );
    showMessage('Saved');
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsetsDirectional.all(gutterOf(context)),
    child: Column(
      children: [
        Expanded(
          child: TextField(
            controller: _controller,
            expands: true,
            maxLines: null,
            autocorrect: false,
            enableSuggestions: false,
            textAlignVertical: TextAlignVertical.top,
            style: monospace,
            decoration: const InputDecoration(
              labelText: 'Core configuration',
              alignLabelWithHint: true,
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          spacing: 12,
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => run(_check),
                child: const Text('Check'),
              ),
            ),
            Expanded(
              child: FilledButton(
                onPressed: () => run(_save),
                child: const Text('Save'),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}
