import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/format.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/v2ray_box_types.dart';
import '../../../../core/widgets/feedback.dart';
import '../../../profiles/domain/saved_profile.dart';
import '../../../profiles/presentation/profiles_controller.dart';
import '../../../settings/domain/app_settings.dart';
import '../../../settings/presentation/setting_names.dart';
import '../../../settings/presentation/settings_controller.dart';
import '../../domain/connection_info.dart';
import '../connection_controller.dart';
import 'route_line.dart';
import 'speed_chart.dart';

/// The state of the connection, its speed, and the one button that matters.
class StatusPanel extends ConsumerWidget {
  const StatusPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final connection = ref.watch(connectionControllerProvider);
    final controller = ref.read(connectionControllerProvider.notifier);
    final hasServer = ref.watch(
      profilesControllerProvider.select(
        (l) => l.value?.selected.isNotEmpty ?? false,
      ),
    );
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final live = connection.isConnected;
    final background = live ? SignalColors.live : scheme.surfaceContainerLow;
    final color = live ? SignalColors.onLive : scheme.onSurface;
    final muted = live ? SignalColors.onLiveMuted : scheme.onSurfaceVariant;

    return AnimatedContainer(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(color: background, borderRadius: Corners.panel),
      padding: const EdgeInsetsDirectional.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(switch (connection.status) {
              VpnStatus.stopped => 'Not connected',
              VpnStatus.starting => 'Connecting',
              VpnStatus.started => 'Connected',
              VpnStatus.stopping => 'Disconnecting',
            }, style: theme.textTheme.displaySmall!.copyWith(color: color)),
          ),
          const SizedBox(height: 4),
          DefaultTextStyle(
            style: theme.textTheme.bodyLarge!.copyWith(
              color: muted,
              fontFeatures: tabularFigures,
            ),
            child: _Subtitle(connection),
          ),
          const SizedBox(height: 28),
          RouteLine(
            stops: _stops(ref),
            connected: live,
            connecting: connection.isBusy,
            color: color,
            mutedColor: live ? muted : scheme.outline,
            background: background,
          ),
          const SizedBox(height: 28),
          if (live) ...[const _LiveNumbers(), const SizedBox(height: 24)],
          _ConnectButton(
            connection: connection,
            onPressed: switch (connection.status) {
              VpnStatus.stopped when !hasServer => null,
              VpnStatus.stopped => () => run(controller.connect),
              VpnStatus.stopping => null,
              _ => () => run(controller.disconnect),
            },
          ),
        ],
      ),
    );
  }

  static List<RouteStop> _stops(WidgetRef ref) {
    final settings =
        ref.watch(settingsControllerProvider).value ?? const AppSettings();
    final perApp =
        ref.watch(perAppControllerProvider).value ?? const PerAppSettings();
    final library = ref.watch(profilesControllerProvider).value;
    final selected = library?.selected ?? const <SavedProfile>[];
    // A complete configuration brings its own core.
    final engine = switch (selected) {
      [ConfigEntry(:final engine?)] => engine,
      _ => settings.engine,
    };
    final port = settings.options.socksPort;
    return [
      (
        icon: Icons.devices_outlined,
        label: switch (settings.mode) {
          VpnMode.proxy => port == 0 ? 'Local port' : 'Port $port',
          VpnMode.vpn => switch (perApp.mode) {
            PerAppProxyMode.include when perApp.included.isNotEmpty =>
              perApp.included.length == 1
                  ? '1 app'
                  : '${perApp.included.length} apps',
            PerAppProxyMode.exclude when perApp.excluded.isNotEmpty =>
              'All but ${perApp.excluded.length}',
            _ => 'All apps',
          },
        },
      ),
      (icon: Icons.memory_outlined, label: engineName(engine)),
      (
        icon: Icons.dns_outlined,
        label: switch (selected.length) {
          0 => 'No server',
          1 => selected.first.name,
          final n => '$n servers',
        },
      ),
      (icon: Icons.public_outlined, label: 'Internet'),
    ];
  }
}

class _Subtitle extends StatelessWidget {
  const _Subtitle(this.connection);

  final ConnectionInfo connection;

  @override
  Widget build(BuildContext context) {
    final since = connection.since;
    return switch (connection.status) {
      VpnStatus.stopped => const Text('Apps use the network directly.'),
      VpnStatus.starting => const Text('Starting the core and the tunnel.'),
      VpnStatus.stopping => const Text('Closing the connection.'),
      VpnStatus.started when since != null => StreamBuilder(
        stream: Stream<void>.periodic(const Duration(seconds: 1)),
        builder: (_, _) =>
            Text('For ${formatDuration(DateTime.now().difference(since))}'),
      ),
      VpnStatus.started => const Text('Since before the app was opened.'),
    };
  }
}

class _LiveNumbers extends ConsumerWidget {
  const _LiveNumbers();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final speed = ref.watch(speedControllerProvider);
    final delay = ref.watch(activeDelayControllerProvider);
    return Column(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            Expanded(
              child: _Number(
                'Download',
                '${formatBytes(speed.latest.downlink)}/s',
              ),
            ),
            Expanded(
              child: _Number('Upload', '${formatBytes(speed.latest.uplink)}/s'),
            ),
            Expanded(
              child: _Number(
                'Delay',
                delay.isLoading
                    ? '...'
                    : switch (delay.value) {
                        null || < 0 => 'No reply',
                        final ms => '$ms ms',
                      },
                tooltip: 'Measure the delay again',
                onTap: ref.read(activeDelayControllerProvider.notifier).measure,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SpeedChart(history: speed, color: SignalColors.onLive),
      ],
    );
  }
}

class _Number extends StatelessWidget {
  const _Number(this.label, this.value, {this.tooltip, this.onTap});

  final String label;
  final String value;
  final String? tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final content = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 4,
            children: [
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodySmall!.copyWith(
                    color: SignalColors.onLiveMuted,
                  ),
                ),
              ),
              if (onTap != null)
                const Icon(
                  Icons.refresh,
                  size: 14,
                  color: SignalColors.onLiveMuted,
                ),
            ],
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              value,
              maxLines: 1,
              style: text.titleLarge!.copyWith(color: SignalColors.onLive),
            ),
          ),
        ],
      ),
    );
    return onTap == null
        ? content
        : Tooltip(
            message: tooltip!,
            child: InkResponse(
              onTap: onTap,
              containedInkWell: true,
              borderRadius: Corners.field,
              highlightShape: BoxShape.rectangle,
              child: content,
            ),
          );
  }
}

class _ConnectButton extends StatelessWidget {
  const _ConnectButton({required this.connection, required this.onPressed});

  final ConnectionInfo connection;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final live = connection.isConnected;
    return FilledButton(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(56),
        backgroundColor: live ? SignalColors.onLive : null,
        foregroundColor: live ? SignalColors.live : null,
      ),
      onPressed: onPressed,
      child: Text(switch (connection.status) {
        VpnStatus.stopped => 'Connect',
        VpnStatus.starting => 'Cancel',
        VpnStatus.started => 'Disconnect',
        VpnStatus.stopping => 'Disconnecting',
      }),
    );
  }
}
