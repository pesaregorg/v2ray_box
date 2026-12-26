import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/v2ray_box_types.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/layout.dart';
import '../domain/app_settings.dart';
import '../domain/setting_rules.dart';
import 'per_app_page.dart';
import 'routing_page.dart';
import 'settings_controller.dart';
import 'widgets/setting_rows.dart';

/// Options for the next connection and for the app. A row is only there when
/// it does something with the chosen core and mode on this device.
class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings =
        ref.watch(settingsControllerProvider).value ?? const AppSettings();
    final info = ref.watch(coreInfoProvider).value ?? const CoreInfo();
    final sections = _Sections(context, ref, settings, info);
    final first = [sections.traffic(), sections.tls(), sections.dns()];
    final second = [
      sections.localProxy(),
      sections.tunnel(),
      sections.tests(),
      sections.device(),
      sections.app(),
    ];
    final gutter = gutterOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= wideLayout - 200;
        return SingleChildScrollView(
          padding: EdgeInsetsDirectional.fromSTEB(gutter, 0, gutter, gutter),
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: wide ? 1120 : 640),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const PageTitle('Settings'),
                  if (wide)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 16,
                      children: [
                        Expanded(child: _column(first)),
                        Expanded(child: _column(second)),
                      ],
                    )
                  else
                    _column([...first, ...second]),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  static Widget _column(List<SettingSection> sections) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 12,
    children: [
      for (final s in sections)
        if (s.children.isNotEmpty) s,
    ],
  );
}

class _Sections {
  _Sections(this.context, this.ref, this.settings, this.info);

  final BuildContext context;
  final WidgetRef ref;
  final AppSettings settings;
  final CoreInfo info;

  ConfigOptions get o => settings.options;
  bool get xray => settings.engine == CoreEngine.xray;
  bool get singbox => settings.engine == CoreEngine.singbox;
  bool get vpn => settings.mode == VpnMode.vpn;

  /// The start and notification options exist on Android, and the package has
  /// no capability of their own for them; per-app proxy is Android's too.
  bool get android => info.supports(PlatformCapability.perApp);

  /// The two tunnel options of iOS have no capability either.
  bool get ios => defaultTargetPlatform == TargetPlatform.iOS;

  /// The system proxy exists on the desktop platforms.
  bool get desktop => info.supports(PlatformCapability.systemProxy);

  void options(ConfigOptions Function(ConfigOptions) change) => run(
    () => ref.read(settingsControllerProvider.notifier).changeOptions(change),
  );

  void changeApp(AppPreferences Function(AppPreferences) change) => run(
    () => ref.read(settingsControllerProvider.notifier).changeApp(change),
  );

  SettingSection traffic() {
    final perApp =
        ref.watch(perAppControllerProvider).value ?? const PerAppSettings();
    return SettingSection(
      title: 'What goes through the server',
      children: [
        LinkRow(
          title: 'Routing',
          subtitle: 'Send or block by region, name or address',
          value: _routing(o.routing),
          onTap: () => openPage<void>(context, const RoutingPage()),
        ),
        if (android && vpn)
          LinkRow(
            title: 'Apps',
            subtitle: 'Which apps use the tunnel',
            value: switch (perApp.mode) {
              PerAppProxyMode.off => 'All',
              PerAppProxyMode.include => 'Only ${perApp.included.length}',
              PerAppProxyMode.exclude => 'All but ${perApp.excluded.length}',
            },
            onTap: () => openPage<void>(context, const PerAppPage()),
          ),
        ChoiceRow(
          title: 'IPv6',
          values: Ipv6Mode.values,
          name: (m) => switch (m) {
            Ipv6Mode.disable => 'Off',
            Ipv6Mode.preferIpv4 => 'Prefer IPv4',
            Ipv6Mode.preferIpv6 => 'Prefer IPv6',
            Ipv6Mode.only => 'IPv6 only',
          },
          value: o.ipv6Mode,
          onChanged: (v) => options((o) => o.copyWith(ipv6Mode: v)),
        ),
      ],
    );
  }

  static String _routing(RoutingOptions r) {
    final count =
        (r.directRegion != null ? 1 : 0) +
        (r.blockAds ? 1 : 0) +
        (r.blockQuic ? 1 : 0) +
        r.activeRules.length;
    return switch (count) {
      0 => r.bypassLan ? 'All but LAN' : 'Everything',
      1 => '1 rule',
      _ => '$count rules',
    };
  }

  SettingSection tls() {
    final f = o.fragment;
    final m = o.mux;
    void fragment(FragmentOptions v) => options((o) => o.copyWith(fragment: v));
    void mux(MuxOptions v) => options((o) => o.copyWith(mux: v));
    return SettingSection(
      title: 'Against blocking',
      children: [
        SwitchRow(
          title: 'Split the TLS handshake',
          subtitle: 'Hides the server name from filters',
          value: f.enabled,
          onChanged: (v) => fragment(f.copyWith(enabled: v)),
        ),
        // sing-box picks the sizes and pauses itself.
        if (f.enabled && xray) ...[
          TextRow(
            title: 'Packets',
            helper: 'tlshello, or a range of packets such as 1-3.',
            value: f.packets,
            validate: (v) => v == 'tlshello' ? null : SettingRules.range(v),
            onChanged: (v) => fragment(f.copyWith(packets: v)),
          ),
          TextRow(
            title: 'Piece size',
            helper: 'Bytes, as a range.',
            value: f.length,
            shown: '${f.length} bytes',
            validate: SettingRules.range,
            onChanged: (v) => fragment(f.copyWith(length: v)),
          ),
          TextRow(
            title: 'Pause between pieces',
            helper: 'Milliseconds, as a range.',
            value: f.delay,
            shown: '${f.delay} ms',
            validate: SettingRules.range,
            onChanged: (v) => fragment(f.copyWith(delay: v)),
          ),
        ],
        if (xray)
          SwitchRow(
            title: 'Noise before UDP',
            subtitle: 'For Hysteria2, WireGuard and mKCP',
            value: f.noise,
            onChanged: (v) => fragment(f.copyWith(noise: v)),
          ),
        SwitchRow(
          title: 'Multiplexing',
          subtitle: singbox
              ? 'Many connections over one. The server must be sing-box '
                    'with multiplex on'
              : 'Many connections over one. The server must be Xray or V2Ray',
          value: m.enabled,
          onChanged: (v) => mux(m.copyWith(enabled: v)),
        ),
        if (m.enabled) ...[
          TextRow(
            title: 'Streams per connection',
            value: '${m.maxStreams}',
            keyboard: TextInputType.number,
            validate: (v) => SettingRules.number(v, 1, 128),
            onChanged: (v) => mux(m.copyWith(maxStreams: int.parse(v))),
          ),
          if (singbox) ...[
            ChoiceRow(
              title: 'Multiplex protocol',
              values: const ['h2mux', 'smux', 'yamux'],
              name: (v) => v,
              value: m.protocol,
              onChanged: (v) => mux(m.copyWith(protocol: v)),
            ),
            SwitchRow(
              title: 'Padding',
              value: m.padding,
              onChanged: (v) => mux(m.copyWith(padding: v)),
            ),
          ],
        ],
      ],
    );
  }

  SettingSection dns() {
    final d = o.dns;
    void dns(DnsOptions v) => options((o) => o.copyWith(dns: v));
    final forms = singbox
        ? '8.8.8.8, tcp://8.8.8.8, tls://8.8.8.8 or '
              'https://8.8.8.8/dns-query.'
        : '8.8.8.8, tcp://8.8.8.8 or https://8.8.8.8/dns-query.';
    String? check(String v, {required bool ipOnly}) =>
        xray && v.startsWith('tls://')
        ? 'Xray does not know tls://. Use https://.'
        : SettingRules.dns(v, ipOnly: ipOnly);
    return SettingSection(
      title: 'DNS',
      children: [
        TextRow(
          title: 'Through the server',
          helper: 'Resolves the names of proxied sites: $forms',
          value: d.remote,
          validate: (v) => check(v, ipOnly: false),
          onChanged: (v) => dns(d.copyWith(remote: v)),
        ),
        TextRow(
          title: 'Direct',
          helper:
              'Resolves the name of the server itself and of direct sites: '
              '$forms It must be an IP address.',
          value: d.direct,
          validate: (v) => check(v, ipOnly: true),
          onChanged: (v) => dns(d.copyWith(direct: v)),
        ),
        if (vpn)
          SwitchRow(
            title: 'Fake DNS',
            subtitle: 'Answer at once and let the server resolve the name',
            value: d.fakeDns,
            onChanged: (v) => dns(d.copyWith(fakeDns: v)),
          ),
      ],
    );
  }

  SettingSection localProxy() => SettingSection(
    title: 'Local proxy',
    description: vpn ? 'Open in VPN mode too, for apps that want it.' : null,
    children: [
      TextRow(
        title: singbox ? 'SOCKS5 and HTTP port' : 'SOCKS5 port',
        value: '${o.socksPort}',
        shown: o.socksPort == 0 ? 'Any free port' : null,
        keyboard: TextInputType.number,
        validate: (v) => _port(v, xray ? o.httpPort : 0),
        onChanged: (v) => options((o) => o.copyWith(socksPort: int.parse(v))),
      ),
      if (xray)
        TextRow(
          title: 'HTTP port',
          value: '${o.httpPort}',
          shown: o.httpPort == 0 ? 'Any free port' : null,
          keyboard: TextInputType.number,
          validate: (v) => _port(v, o.socksPort),
          onChanged: (v) => options((o) => o.copyWith(httpPort: int.parse(v))),
        ),
      SwitchRow(
        title: 'Share with the local network',
        subtitle: o.allowLan && !o.hasProxyAuth
            ? 'Set a user name: anyone on this network can use the proxy'
            : 'Other devices can use the ports of this one',
        value: o.allowLan,
        onChanged: (v) => options((o) => o.copyWith(allowLan: v)),
      ),
      TextRow(
        title: 'User name',
        helper: 'Leave empty for a proxy without a password.',
        value: o.proxyUsername,
        onChanged: (v) => options((o) => o.copyWith(proxyUsername: v)),
      ),
      if (o.hasProxyAuth)
        TextRow(
          title: 'Password',
          value: o.proxyPassword,
          shown: o.proxyPassword.isEmpty ? null : 'Set',
          onChanged: (v) => options((o) => o.copyWith(proxyPassword: v)),
        ),
      if (desktop && !vpn)
        SwitchRow(
          title: 'Set the system proxy',
          subtitle: o.systemProxy && o.hasProxyAuth
              ? 'Remove the user name: a system proxy cannot log in'
              : 'Point this computer at the local port while connected',
          value: o.systemProxy,
          onChanged: (v) => options((o) => o.copyWith(systemProxy: v)),
        ),
    ],
  );

  static String? _port(String text, int other) =>
      SettingRules.port(text) ??
      (text != '0' && text == '$other' ? 'The other port uses it.' : null);

  SettingSection tunnel() {
    final t = o.tun;
    void tun(TunOptions v) => options((o) => o.copyWith(tun: v));
    return SettingSection(
      title: vpn ? 'Tunnel and core' : 'Core',
      children: [
        if (vpn) ...[
          TextRow(
            title: 'MTU',
            helper: 'Lower it when some sites load only halfway.',
            value: '${t.mtu}',
            keyboard: TextInputType.number,
            validate: (v) => SettingRules.number(v, 1280, 9000),
            onChanged: (v) => tun(t.copyWith(mtu: int.parse(v))),
          ),
          // On Android, Xray owns the tunnel for sing-box too.
          if (singbox && !android)
            ChoiceRow(
              title: 'IP stack',
              values: TunStack.values,
              name: (s) => switch (s) {
                TunStack.mixed => 'Mixed',
                TunStack.system => 'System',
                TunStack.gvisor => 'gVisor',
              },
              value: t.stack,
              onChanged: (v) => tun(t.copyWith(stack: v)),
            ),
          if (singbox && desktop)
            SwitchRow(
              title: 'Strict routing',
              subtitle: 'Keeps traffic from leaking past the tunnel',
              value: t.strictRoute,
              onChanged: (v) => tun(t.copyWith(strictRoute: v)),
            ),
        ],
        SwitchRow(
          title: 'Detect site names',
          subtitle: 'Lets rules for names match apps that connect by address',
          value: o.sniffing,
          onChanged: (v) => options((o) => o.copyWith(sniffing: v)),
        ),
        if (o.sniffing && xray)
          SwitchRow(
            title: 'Use detected names for routing only',
            value: o.sniffRouteOnly,
            onChanged: (v) => options((o) => o.copyWith(sniffRouteOnly: v)),
          ),
        ChoiceRow(
          title: 'Core log',
          values: LogLevel.values,
          name: (l) => switch (l) {
            LogLevel.debug => 'Everything',
            LogLevel.info => 'Information',
            LogLevel.warning => 'Warnings',
            LogLevel.error => 'Errors',
            LogLevel.none => 'Nothing',
          },
          value: o.logLevel,
          onChanged: (v) => options((o) => o.copyWith(logLevel: v)),
        ),
      ],
    );
  }

  SettingSection tests() => SettingSection(
    title: 'Delay tests',
    children: [
      TextRow(
        title: 'Test address',
        helper: 'A small page that answers fast. Must start with https://.',
        value: o.connectionTestUrl,
        shown: Uri.tryParse(o.connectionTestUrl)?.host,
        keyboard: TextInputType.url,
        validate: SettingRules.httpsUrl,
        onChanged: (v) => options((o) => o.copyWith(connectionTestUrl: v)),
      ),
      ChoiceRow(
        title: 'Test groups every',
        values: const [1, 3, 5, 10, 30],
        name: (m) => m == 1 ? '1 minute' : '$m minutes',
        value: o.connectionTestInterval.inMinutes,
        onChanged: (v) => options(
          (o) => o.copyWith(connectionTestInterval: Duration(minutes: v)),
        ),
      ),
    ],
  );

  SettingSection device() {
    final a = settings.app;
    return SettingSection(
      title: 'This device',
      children: [
        if (ios && vpn) ...[
          SwitchRow(
            title: 'Block traffic without the tunnel',
            subtitle: 'Until you disconnect',
            value: a.killSwitch,
            onChanged: (v) => changeApp((a) => a.copyWith(killSwitch: v)),
          ),
          SwitchRow(
            title: 'Bring the tunnel back',
            subtitle: 'After a crash or a restart of the phone',
            value: a.onDemand,
            onChanged: (v) => changeApp((a) => a.copyWith(onDemand: v)),
          ),
        ],
        if (android) ...[
          SwitchRow(
            title: 'Connect after a restart',
            subtitle: 'Uses the last connection',
            value: a.startOnBoot,
            onChanged: (v) => changeApp((a) => a.copyWith(startOnBoot: v)),
          ),
          SwitchRow(
            title: 'Quick Settings tile',
            subtitle: 'Then add it from the edit screen of Quick Settings',
            value: a.quickSettingsTile,
            onChanged: (v) =>
                changeApp((a) => a.copyWith(quickSettingsTile: v)),
          ),
          SwitchRow(
            title: 'Speed in the notification',
            value: a.speedInNotification,
            onChanged: (v) =>
                changeApp((a) => a.copyWith(speedInNotification: v)),
          ),
        ],
      ],
    );
  }

  SettingSection app() {
    final a = settings.app;
    return SettingSection(
      title: 'App',
      children: [
        ChoiceRow(
          title: 'Appearance',
          values: AppAppearance.values,
          name: (v) => switch (v) {
            AppAppearance.system => 'Like the system',
            AppAppearance.light => 'Light',
            AppAppearance.dark => 'Dark',
          },
          value: a.appearance,
          onChanged: (v) => changeApp((a) => a.copyWith(appearance: v)),
        ),
        SwitchRow(
          title: 'Update subscriptions through the server',
          subtitle: 'For providers that are blocked here',
          value: a.subscriptionsThroughProxy,
          onChanged: (v) =>
              changeApp((a) => a.copyWith(subscriptionsThroughProxy: v)),
        ),
      ],
    );
  }
}
