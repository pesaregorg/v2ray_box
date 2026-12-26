import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Width from which there is room for two columns.
const wideLayout = 960.0;

/// Space at the screen edges, larger where there is room.
double gutterOf(BuildContext context) =>
    MediaQuery.widthOf(context) < 600 ? 16 : 28;

/// A surface that groups what belongs together.
class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsetsDirectional.all(20),
    this.color,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;

  @override
  Widget build(BuildContext context) => Material(
    color: color ?? Theme.of(context).colorScheme.surfaceContainerLow,
    borderRadius: Corners.panel,
    clipBehavior: Clip.antiAlias,
    child: Padding(padding: padding, child: child),
  );
}

/// The title of a main screen with its actions.
class PageTitle extends StatelessWidget {
  const PageTitle(this.title, {super.key, this.actions = const []});

  final String title;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(top: 20, bottom: 12),
    child: Row(
      children: [
        // As high as a button, so that every title sits at the same place.
        const SizedBox(height: 48),
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              title,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
          ),
        ),
        ...actions,
      ],
    ),
  );
}

/// What a page shows when it has nothing to list.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.text,
    this.action,
  });

  final IconData icon;
  final String title;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: Padding(
          padding: const EdgeInsetsDirectional.symmetric(vertical: 48),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 12,
            children: [
              Icon(icon, size: 40, color: theme.colorScheme.primary),
              Text(
                title,
                style: theme.textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              Text(
                text,
                style: theme.textTheme.bodyMedium!.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
              if (action != null) ...[const SizedBox(height: 4), action!],
            ],
          ),
        ),
      ),
    );
  }
}

/// A sheet from the bottom on a phone, a dialog in a window.
Future<T?> showSheet<T>(BuildContext context, Widget child) {
  if (MediaQuery.widthOf(context) >= 600) {
    return showDialog<T>(
      context: context,
      builder: (_) => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Padding(
            padding: const EdgeInsetsDirectional.all(24),
            child: SingleChildScrollView(child: child),
          ),
        ),
      ),
    );
  }
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => Padding(
      // iOS reports a keyboard inset below zero for a few frames while the
      // keyboard closes, and a negative padding is an error.
      padding: EdgeInsetsDirectional.fromSTEB(
        20,
        0,
        20,
        20 + math.max(0, MediaQuery.viewInsetsOf(context).bottom),
      ),
      child: SafeArea(top: false, child: SingleChildScrollView(child: child)),
    ),
  );
}

Future<T?> openPage<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => page));
