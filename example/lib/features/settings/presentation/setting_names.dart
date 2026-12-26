import '../../../core/v2ray_box_types.dart';

/// Names for display of what the settings choose from.
String engineName(CoreEngine engine) => switch (engine) {
  CoreEngine.xray => 'Xray',
  CoreEngine.singbox => 'sing-box',
};

String modeName(VpnMode mode) => switch (mode) {
  VpnMode.vpn => 'VPN',
  VpnMode.proxy => 'Proxy',
};

String groupName(OutboundGroupType group) => switch (group) {
  OutboundGroupType.urlTest => 'Fastest',
  OutboundGroupType.selector => 'My choice',
  OutboundGroupType.loadBalance => 'Spread',
};
