import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/v2ray_box_types.dart';
import '../../../settings/presentation/setting_names.dart';
import '../../domain/saved_profile.dart';

String transportName(TransportType type) => switch (type) {
  TransportType.tcp => 'TCP',
  TransportType.http => 'HTTP/2',
  TransportType.ws => 'WebSocket',
  TransportType.grpc => 'gRPC',
  TransportType.httpUpgrade => 'HTTPUpgrade',
  TransportType.xhttp => 'XHTTP',
  TransportType.kcp => 'mKCP',
  TransportType.quic => 'QUIC',
};

String securityName(TlsSecurity security) => switch (security) {
  TlsSecurity.none => 'no TLS',
  TlsSecurity.tls => 'TLS',
  TlsSecurity.reality => 'REALITY',
};

/// Protocols that bring their own transport and encryption, where the
/// transport settings say nothing.
const _selfContained = {
  ProxyProtocol.hysteria,
  ProxyProtocol.hysteria2,
  ProxyProtocol.tuic,
  ProxyProtocol.wireguard,
  ProxyProtocol.ssh,
  ProxyProtocol.naive,
  ProxyProtocol.masque,
  ProxyProtocol.anytls,
  ProxyProtocol.snell,
  ProxyProtocol.shadowtls,
  ProxyProtocol.custom,
};

/// `VLESS, WebSocket, TLS`
String profileKind(SavedProfile entry) => switch (entry) {
  ConfigEntry(:final engine) =>
    engine == null
        ? 'Core configuration'
        : '${engineName(engine)} configuration',
  ServerEntry(:final profile) => [
    profile.protocol.displayName,
    if (!_selfContained.contains(profile.protocol)) ...[
      if (profile.transport.type != TransportType.tcp)
        transportName(profile.transport.type),
      if (profile.tls.security != TlsSecurity.none)
        securityName(profile.tls.security),
    ],
  ].join(', '),
};

/// The cores that can run [entry]: `Xray, sing-box`.
String profileCores(SavedProfile entry) {
  final cores = [
    for (final engine in CoreEngine.values)
      if (entry.unsupportedReason(engine) == null) engineName(engine),
  ];
  return switch (cores.length) {
    0 => 'No core',
    1 => '${cores.single} only',
    _ => cores.join(' and '),
  };
}

/// A delay with its colour; the text alone tells the same.
class DelayLabel extends StatelessWidget {
  const DelayLabel(this.delay, {super.key, this.pending = false});

  /// Milliseconds, [failedDelay], or null when unknown.
  final int? delay;
  final bool pending;

  @override
  Widget build(BuildContext context) {
    if (pending) {
      return const SizedBox.square(
        dimension: 16,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          semanticsLabel: 'Testing',
        ),
      );
    }
    final delay = this.delay;
    if (delay == null) return const SizedBox.shrink();
    return Text(
      delay < 0 ? 'No reply' : '$delay ms',
      style: Theme.of(context).textTheme.labelMedium!.copyWith(
        color: SignalColors.of(context).forDelay(delay),
      ),
    );
  }
}
