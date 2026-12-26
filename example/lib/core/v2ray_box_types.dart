/// The value types of `package:v2ray_box`, for every layer.
///
/// `V2rayBox` itself is hidden: only the `data` directories talk to it.
/// `test/architecture_test.dart` checks that.
library;

export 'package:v2ray_box/v2ray_box.dart'
    hide MethodChannelV2rayBox, V2rayBox, V2rayBoxDesktop, V2rayBoxPlatform;
