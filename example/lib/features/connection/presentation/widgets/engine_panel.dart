import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/error_text.dart';
import '../../../../core/v2ray_box_types.dart';
import '../../../../core/widgets/feedback.dart';
import '../../../../core/widgets/layout.dart';
import '../../../settings/domain/app_settings.dart';
import '../../../settings/presentation/setting_names.dart';
import '../../../settings/presentation/settings_controller.dart';
import '../connection_controller.dart';

/// Which core runs, and whether it takes the whole device or local ports.
class EnginePanel extends ConsumerWidget {
  const EnginePanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings =
        ref.watch(settingsControllerProvider).value ?? const AppSettings();
    final controller = ref.read(settingsControllerProvider.notifier);
    final info = ref.watch(coreInfoProvider).value;
    final failure = ref.watch(startupProvider).value;
    final local = ref.watch(
      connectionControllerProvider.select((c) => c.active?.localProxy),
    );
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          _Choice(
            label: 'Core',
            values: CoreEngine.values,
            name: engineName,
            selected: settings.engine,
            enabled: (e) => info == null || info[e].available,
            onChanged: (e) =>
                run(() => controller.change((s) => s.copyWith(engine: e))),
          ),
          _Choice(
            label: 'Mode',
            values: VpnMode.values,
            name: modeName,
            selected: settings.mode,
            enabled: (m) => info == null || info.supports(m.value),
            onChanged: (m) =>
                run(() => controller.change((s) => s.copyWith(mode: m))),
          ),
          Text(
            failure != null
                ? describeError(failure)
                : _explain(settings, info, local),
            style: Theme.of(context).textTheme.bodySmall!.copyWith(
              color: failure != null
                  ? Theme.of(context).colorScheme.error
                  : Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  static String _explain(
    AppSettings settings,
    CoreInfo? info,
    LocalProxySpec? local,
  ) {
    if (info != null && !info[settings.engine].available) {
      return '${engineName(settings.engine)} is not bundled with this app.';
    }
    final desktop = info?.supports(PlatformCapability.systemProxy) ?? false;
    if (settings.mode == VpnMode.vpn) {
      // Only the desktop platforms can set the system proxy, and only they ask.
      return desktop
          ? 'VPN mode carries the traffic of the whole computer. It asks for an '
                'administrator password on every connect.'
          : 'VPN mode carries the traffic of the whole device.';
    }
    final o = settings.options;
    if (desktop && o.systemProxy) {
      return 'Apps that follow the system proxy go through the server.';
    }
    String address(int port) => port == 0 ? 'a free port' : '127.0.0.1:$port';
    // While connected, the running ports: for 0 the package chose a number.
    final socks = local?.anySocksPort ?? o.socksPort;
    final http = local?.anyHttpPort ?? o.httpPort;
    return settings.engine == CoreEngine.xray
        ? 'Only apps that use the proxy at ${address(socks)} (SOCKS5) '
              'or ${address(http)} (HTTP).'
        : 'Only apps that use the proxy at ${address(socks)} '
              '(SOCKS5 and HTTP).';
  }
}

class _Choice<T> extends StatelessWidget {
  const _Choice({
    required this.label,
    required this.values,
    required this.name,
    required this.selected,
    required this.enabled,
    required this.onChanged,
  });

  final String label;
  final List<T> values;
  final String Function(T) name;
  final T selected;
  final bool Function(T) enabled;
  final void Function(T) onChanged;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      SizedBox(
        width: 64,
        child: Text(label, style: Theme.of(context).textTheme.titleSmall),
      ),
      Expanded(
        child: SegmentedButton<T>(
          showSelectedIcon: false,
          segments: [
            for (final value in values)
              ButtonSegment(
                value: value,
                enabled: enabled(value),
                label: Text(name(value), maxLines: 1),
              ),
          ],
          selected: {selected},
          onSelectionChanged: (s) => onChanged(s.single),
        ),
      ),
    ],
  );
}
