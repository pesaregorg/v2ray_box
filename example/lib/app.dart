import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/error_text.dart';
import 'core/routing/app_shell.dart';
import 'core/theme/app_theme.dart';
import 'core/widgets/feedback.dart';
import 'features/connection/presentation/connect_page.dart';
import 'features/connection/presentation/connection_controller.dart';
import 'features/profiles/presentation/profiles_page.dart';
import 'features/settings/domain/app_settings.dart';
import 'features/settings/presentation/settings_controller.dart';
import 'features/settings/presentation/settings_page.dart';
import 'features/tools/presentation/tools_page.dart';

/// The app: theme, main screens, and messages that can come at any time.
class V2rayBoxApp extends ConsumerWidget {
  const V2rayBoxApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Problems the platform reports by itself, wherever the user is.
    ref.listen(vpnAlertsProvider, (_, next) {
      if (next.value case final alert?) showMessage(describeAlert(alert));
    });
    final appearance = ref.watch(
      settingsControllerProvider.select((s) => s.value?.app.appearance),
    );
    final show = ref.read(currentDestinationProvider.notifier).show;
    return MaterialApp(
      title: 'V2Ray Box',
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: messengerKey,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: switch (appearance) {
        AppAppearance.light => ThemeMode.light,
        AppAppearance.dark => ThemeMode.dark,
        AppAppearance.system || null => ThemeMode.system,
      },
      home: AppShell(
        destinations: [
          AppDestination(
            label: 'Connect',
            icon: Icons.route_outlined,
            selectedIcon: Icons.route,
            page: ConnectPage(onChooseServer: () => show(1)),
          ),
          const AppDestination(
            label: 'Servers',
            icon: Icons.dns_outlined,
            selectedIcon: Icons.dns,
            page: ProfilesPage(),
          ),
          const AppDestination(
            label: 'Settings',
            icon: Icons.tune_outlined,
            selectedIcon: Icons.tune,
            page: SettingsPage(),
          ),
          const AppDestination(
            label: 'Tools',
            icon: Icons.terminal_outlined,
            selectedIcon: Icons.terminal,
            page: ToolsPage(),
          ),
        ],
      ),
    );
  }
}
