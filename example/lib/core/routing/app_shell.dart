import 'package:material_ui/material_ui.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

part 'app_shell.g.dart';

/// A main screen.
class AppDestination {
  const AppDestination({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.page,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final Widget page;
}

/// Index of the main screen in front.
@Riverpod(keepAlive: true)
class CurrentDestination extends _$CurrentDestination {
  @override
  int build() => 0;

  void show(int index) => state = index;
}

/// The main screens with a bar below on a phone, a rail beside them on a
/// tablet and a labelled sidebar in a wide window.
class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.destinations});

  final List<AppDestination> destinations;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final width = MediaQuery.widthOf(context);
    final index = ref.watch(currentDestinationProvider);
    final show = ref.read(currentDestinationProvider.notifier).show;
    // Keeps scroll positions and running filters when switching.
    final pages = IndexedStack(
      index: index,
      children: [
        for (final (i, d) in destinations.indexed)
          TickerMode(enabled: i == index, child: d.page),
      ],
    );
    if (width < 600) {
      return Scaffold(
        body: SafeArea(bottom: false, child: pages),
        bottomNavigationBar: NavigationBar(
          selectedIndex: index,
          onDestinationSelected: show,
          destinations: [
            for (final d in destinations)
              NavigationDestination(
                icon: Icon(d.icon),
                selectedIcon: Icon(d.selectedIcon),
                label: d.label,
              ),
          ],
        ),
      );
    }
    final scheme = Theme.of(context).colorScheme;
    final extended = width >= 1100;
    return Scaffold(
      body: Row(
        children: [
          NavigationRail(
            extended: extended,
            minExtendedWidth: 208,
            backgroundColor: scheme.surfaceContainerLow,
            indicatorColor: scheme.secondaryContainer,
            labelType: extended ? null : NavigationRailLabelType.all,
            leading: const SizedBox(height: 12),
            selectedIndex: index,
            onDestinationSelected: show,
            destinations: [
              for (final d in destinations)
                NavigationRailDestination(
                  icon: Icon(d.icon),
                  selectedIcon: Icon(d.selectedIcon),
                  label: Text(d.label),
                ),
            ],
          ),
          Expanded(child: SafeArea(child: pages)),
        ],
      ),
    );
  }
}
