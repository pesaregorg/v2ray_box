import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/error_text.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/v2ray_box_types.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/layout.dart';
import '../../settings/presentation/setting_names.dart';
import '../../settings/presentation/settings_controller.dart';
import '../domain/profile_library.dart';
import '../profiles_providers.dart';
import 'profiles_controller.dart';

/// The JSON that a connection would hand to the core, read-only.
class ConfigPage extends ConsumerStatefulWidget {
  const ConfigPage({super.key, this.entryId});

  /// The entry to show; the current selection when null.
  final String? entryId;

  @override
  ConsumerState<ConfigPage> createState() => _ConfigPageState();
}

class _ConfigPageState extends ConsumerState<ConfigPage> {
  CoreEngine? _engine;

  Future<void> _check(String config, CoreEngine engine) async {
    final problem = await ref
        .read(profilesRepositoryProvider)
        .checkConfig(config, engine: engine);
    showMessage(problem.isEmpty ? '${engineName(engine)} accepts it' : problem);
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsControllerProvider).value;
    final library =
        ref.watch(profilesControllerProvider).value ?? const ProfileLibrary();
    final entry = library.find(widget.entryId);
    final entries = widget.entryId == null ? library.selected : [?entry];
    final engine = _engine ?? settings?.engine ?? CoreEngine.xray;

    String? config;
    String? problem;
    if (entries.isEmpty) {
      problem = 'Choose a server first.';
    } else {
      try {
        config = ref
            .watch(profilesRepositoryProvider)
            .buildConfig(library.resolve(entries), engine, library.group);
      } on V2rayBoxException catch (e) {
        problem = describeError(e);
      }
    }

    return Scaffold(
      appBar: AppBar(
        // Short enough for a phone: the longer name was cut off there.
        title: const Text('Configuration'),
        actions: [
          if (config != null) ...[
            IconButton(
              tooltip: 'Copy',
              onPressed: () => copyText(config!, 'Configuration'),
              icon: const Icon(Icons.copy_outlined),
            ),
            TextButton(
              onPressed: () => run(() => _check(config!, engine)),
              child: const Text('Check'),
            ),
            const SizedBox(width: 8),
          ],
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
              child: SegmentedButton<CoreEngine>(
                showSelectedIcon: false,
                segments: [
                  for (final e in CoreEngine.values)
                    ButtonSegment(value: e, label: Text(engineName(e))),
                ],
                selected: {engine},
                onSelectionChanged: (s) => setState(() => _engine = s.single),
              ),
            ),
            Expanded(
              child: config == null
                  ? EmptyState(
                      icon: Icons.data_object,
                      title: 'Nothing to show',
                      text: problem!,
                    )
                  : CodeView(config),
            ),
          ],
        ),
      ),
    );
  }
}

/// [json] with line breaks and indents.
String prettyJson(String json) =>
    const JsonEncoder.withIndent('  ').convert(jsonDecode(json));

/// Selectable monospaced text that scrolls both ways and reads left to right
/// in every language.
class CodeView extends StatelessWidget {
  const CodeView(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.ltr,
    child: SingleChildScrollView(
      padding: EdgeInsetsDirectional.all(gutterOf(context)),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SelectableText(text, style: monospace),
      ),
    ),
  );
}
