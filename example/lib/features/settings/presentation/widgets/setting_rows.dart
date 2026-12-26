import 'package:material_ui/material_ui.dart';

import '../../../../core/widgets/feedback.dart';
import '../../../../core/widgets/layout.dart';

/// A titled panel of settings. Rows that do not apply are left out by passing
/// them behind an `if`; an empty section disappears.
class SettingSection extends StatelessWidget {
  const SettingSection({
    super.key,
    required this.title,
    this.description,
    required this.children,
  });

  final String title;
  final String? description;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Panel(
      padding: const EdgeInsetsDirectional.only(top: 18, bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 20),
            child: Text(title, style: theme.textTheme.titleMedium),
          ),
          if (description != null)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 2, 20, 0),
              child: Text(
                description!,
                style: theme.textTheme.bodySmall!.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          const SizedBox(height: 6),
          ...children,
        ],
      ),
    );
  }
}

const _padding = EdgeInsetsDirectional.symmetric(horizontal: 20);

class SwitchRow extends StatelessWidget {
  const SwitchRow({
    super.key,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => SwitchListTile(
    contentPadding: _padding,
    title: Text(title),
    subtitle: subtitle == null ? null : Text(subtitle!),
    value: value,
    onChanged: onChanged,
  );
}

/// A value out of a short list, chosen in a menu.
class ChoiceRow<T> extends StatelessWidget {
  const ChoiceRow({
    super.key,
    required this.title,
    this.subtitle,
    required this.values,
    required this.name,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String? subtitle;
  final List<T> values;
  final String Function(T) name;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => MenuAnchor(
    alignmentOffset: const Offset(20, 0),
    menuChildren: [
      for (final v in values)
        MenuItemButton(
          leadingIcon: Icon(
            Icons.check,
            color: v == value ? null : const Color(0x00000000),
          ),
          onPressed: () => onChanged(v),
          child: Text(name(v)),
        ),
    ],
    builder: (context, menu, _) => _ValueRow(
      title: title,
      subtitle: subtitle,
      value: name(value),
      icon: Icons.unfold_more,
      onTap: () => menu.isOpen ? menu.close() : menu.open(),
    ),
  );
}

/// A text or number, edited in a dialog.
class TextRow extends StatelessWidget {
  const TextRow({
    super.key,
    required this.title,
    this.subtitle,
    this.helper,
    required this.value,
    this.shown,
    this.keyboard,
    this.validate,
    required this.onChanged,
  });

  final String title;
  final String? subtitle;

  /// Explains in the dialog what is accepted.
  final String? helper;
  final String value;

  /// What the row shows in place of [value].
  final String? shown;
  final TextInputType? keyboard;

  /// Returns the problem with a text, or null when it is fine.
  final String? Function(String)? validate;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => _ValueRow(
    title: title,
    subtitle: subtitle,
    value: shown ?? (value.isEmpty ? 'None' : value),
    onTap: () async {
      final text = await askText(
        context,
        title: title,
        value: value,
        helper: helper,
        keyboard: keyboard,
        validate: validate,
      );
      if (text != null && text != value) onChanged(text);
    },
  );
}

/// Opens another page.
class LinkRow extends StatelessWidget {
  const LinkRow({
    super.key,
    required this.title,
    this.subtitle,
    this.value,
    required this.onTap,
  });

  final String title;
  final String? subtitle;
  final String? value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _ValueRow(
    title: title,
    subtitle: subtitle,
    value: value,
    icon: Icons.chevron_right,
    onTap: onTap,
  );
}

class _ValueRow extends StatelessWidget {
  const _ValueRow({
    required this.title,
    this.subtitle,
    this.value,
    this.icon,
    required this.onTap,
  });

  final String title;
  final String? subtitle;
  final String? value;
  final IconData? icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: 20,
            vertical: 8,
          ),
          child: Row(
            spacing: 12,
            children: [
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(title, style: theme.textTheme.bodyLarge),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        style: theme.textTheme.bodyMedium!.copyWith(
                          color: muted,
                        ),
                      ),
                  ],
                ),
              ),
              if (value != null)
                Expanded(
                  flex: 2,
                  child: Text(
                    value!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: theme.textTheme.bodyMedium!.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              if (icon != null) Icon(icon, size: 20, color: muted),
            ],
          ),
        ),
      ),
    );
  }
}
