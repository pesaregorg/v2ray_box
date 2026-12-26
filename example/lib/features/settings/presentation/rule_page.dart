import 'package:material_ui/material_ui.dart';

import '../../../core/v2ray_box_types.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/layout.dart';

/// Edits one routing rule and returns it.
class RulePage extends StatefulWidget {
  const RulePage({super.key, this.rule});

  /// The rule to change; null for a new one.
  final RoutingRule? rule;

  @override
  State<RulePage> createState() => _RulePageState();
}

class _RulePageState extends State<RulePage> {
  late final _name = TextEditingController(text: widget.rule?.name);
  late final _domains = TextEditingController(
    text: widget.rule?.domains.join('\n'),
  );
  late final _ips = TextEditingController(text: widget.rule?.ips.join('\n'));
  late final _ports = TextEditingController(
    text: widget.rule?.ports.join(', '),
  );
  late var _target = widget.rule?.target ?? RouteTarget.direct;
  late var _network = widget.rule?.network;

  @override
  void dispose() {
    for (final c in [_name, _domains, _ips, _ports]) {
      c.dispose();
    }
    super.dispose();
  }

  static List<String> _items(TextEditingController controller) => [
    for (final item in controller.text.split(RegExp(r'[\s,]+')))
      if (item.isNotEmpty) item,
  ];

  void _save() {
    final rule = RoutingRule(
      name: _name.text.trim(),
      enabled: widget.rule?.enabled ?? true,
      target: _target,
      domains: _items(_domains),
      ips: _items(_ips),
      ports: _items(_ports),
      network: _network,
      protocols: widget.rule?.protocols ?? const [],
    );
    if (rule.ports.any((p) => !RegExp(r'^\d+(-\d+)?$').hasMatch(p))) {
      showMessage('Ports are numbers or ranges, such as 443 or 1000-2000.');
    } else if (rule.domains.isEmpty &&
        rule.ips.isEmpty &&
        rule.ports.isEmpty &&
        rule.network == null &&
        rule.protocols.isEmpty) {
      showMessage('Enter at least one name, address or port.');
    } else {
      Navigator.pop(context, rule);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.rule == null ? 'New rule' : 'Rule'),
      actions: [
        TextButton(onPressed: _save, child: const Text('Save')),
        const SizedBox(width: 8),
      ],
    ),
    body: SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsetsDirectional.all(gutterOf(context)),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 20,
              children: [
                SegmentedButton<RouteTarget>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                      value: RouteTarget.proxy,
                      label: Text('Server'),
                    ),
                    ButtonSegment(
                      value: RouteTarget.direct,
                      label: Text('Direct'),
                    ),
                    ButtonSegment(
                      value: RouteTarget.block,
                      label: Text('Block'),
                    ),
                  ],
                  selected: {_target},
                  onSelectionChanged: (s) => setState(() => _target = s.single),
                ),
                TextField(
                  controller: _domains,
                  minLines: 2,
                  maxLines: 6,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: 'Site names',
                    helperText:
                        'example.com with its subdomains, or with full:, '
                        'keyword:, regexp: or geosite: in front.',
                    helperMaxLines: 3,
                  ),
                ),
                TextField(
                  controller: _ips,
                  minLines: 2,
                  maxLines: 6,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: 'Addresses',
                    helperText: '192.0.2.7, 192.0.2.0/24 or geoip:de',
                  ),
                ),
                TextField(
                  controller: _ports,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: 'Ports',
                    helperText: '443, 1000-2000',
                  ),
                ),
                SegmentedButton<String?>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: null, label: Text('TCP and UDP')),
                    ButtonSegment(value: 'tcp', label: Text('TCP')),
                    ButtonSegment(value: 'udp', label: Text('UDP')),
                  ],
                  selected: {_network},
                  onSelectionChanged: (s) =>
                      setState(() => _network = s.single),
                ),
                TextField(
                  controller: _name,
                  decoration: const InputDecoration(
                    labelText: 'Name (optional)',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
