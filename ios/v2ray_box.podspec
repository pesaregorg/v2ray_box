Pod::Spec.new do |s|
  s.name             = 'v2ray_box'
  s.version          = '2.0.0'
  s.summary          = 'Flutter VPN and proxy plugin with Xray-core and sing-box.'
  s.description      = <<-DESC
Controls packet tunnel extensions that run Xray-core or sing-box. The app target
needs no core framework; LibXray.xcframework and Libbox.xcframework are linked
into the extension targets.
                       DESC
  s.homepage         = 'https://github.com/pesaregorg/v2ray_box'
  s.license          = { :type => 'MIT', :file => '../LICENSE' }
  s.author           = { 'Mohammad Masoudi' => 'https://github.com/pesaregorg' }
  s.source           = { :path => '.' }
  s.source_files     = 'v2ray_box/Sources/v2ray_box/**/*.swift'
  s.resource_bundles = {
    'v2ray_box_privacy' => ['v2ray_box/Sources/v2ray_box/PrivacyInfo.xcprivacy']
  }
  s.dependency 'Flutter'
  s.platform         = :ios, '15.0'
  s.swift_version    = '5.0'
  s.frameworks       = 'NetworkExtension'
  s.pod_target_xcconfig = {
    'DEFINES_MODULE' => 'YES',
    'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386'
  }
end
