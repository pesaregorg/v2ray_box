/// Pinned versions of the official releases. The SHA-256 values are the ones
/// GitHub lists for the release files.
library;

/// The Xray-core release that `setup` installs.
const xrayVersion = '26.12.22';

/// The sing-box release that `setup` installs.
const singboxVersion = '1.14.11';

/// A file of an official release.
class CoreRelease {
  const CoreRelease._(this.core, this.url, this.sha256);

  /// `xray` or `sing-box`, which is also the name of the executable.
  final String core;

  /// Where the file is downloaded from.
  final String url;

  /// Hexadecimal, lower case.
  final String sha256;

  /// Name of the file.
  String get fileName => url.substring(url.lastIndexOf('/') + 1);
}

CoreRelease _xray(String target, String sha256) => CoreRelease._(
  'xray',
  'https://github.com/XTLS/Xray-core/releases/download/'
      'v$xrayVersion/Xray-$target.zip',
  sha256,
);

CoreRelease _singbox(String target, String sha256) => CoreRelease._(
  'sing-box',
  'https://github.com/SagerNet/sing-box/releases/download/'
      'v$singboxVersion/sing-box-$singboxVersion-$target',
  sha256,
);

/// Both cores by platform and processor.
final Map<(String platform, String arch), List<CoreRelease>> coreReleases = {
  ('macos', 'x64'): [
    _xray(
      'macos-64',
      'feb840618e02b5df981a920f19b00222c5ff939dfde8e56ac2f7b2cf5a91e6da',
    ),
    _singbox(
      'darwin-amd64.tar.gz',
      'b279108c39f7ad7c5c949e41abf451277df2ef6b09c5561739d2df63eb53607b',
    ),
  ],
  ('macos', 'arm64'): [
    _xray(
      'macos-arm64-v8a',
      'c3557df4142391c5d10e9f05ef35bd7ed5ea0bb6e6d847eeb03ec350db2f130d',
    ),
    _singbox(
      'darwin-arm64.tar.gz',
      'd0a70b99f597a6c8fdda1e74f3d378f534dea04c2ca43517f25717545b33f01a',
    ),
  ],
  ('linux', 'x64'): [
    _xray(
      'linux-64',
      '70d9c5eaee8950b117c1a00ee118ae1e65d3bfd4217c7447a4b37b0cb9d7d34e',
    ),
    _singbox(
      'linux-amd64.tar.gz',
      '4ee312005becc6cdb9315508f42238d2908eac62cde895d2000aa278ec7feeec',
    ),
  ],
  ('linux', 'arm64'): [
    _xray(
      'linux-arm64-v8a',
      '8285bb6947cd549abdee391ec022860bdf1230a410b4fc57bd2ecbedbe9c4bd6',
    ),
    _singbox(
      'linux-arm64.tar.gz',
      'ec4d676f4f92b6f75065eb9b8e5ea9a3f4181d0624ba1517b5bebd4409bf4182',
    ),
  ],
  ('windows', 'x64'): [
    _xray(
      'windows-64',
      '911102b2e68f91e38c44a54081657c25c586a1f4119a809b68e24c2e382a369d',
    ),
    _singbox(
      'windows-amd64.zip',
      '8cccfc8e6c8f1fe5c52095f62140b86c0b507a94b94010db4281b7dec7c27405',
    ),
  ],
  ('windows', 'arm64'): [
    _xray(
      'windows-arm64-v8a',
      '7617ed02a0cbe8c1257d042b3adc0ce480df148fbd60dce72259341e606811db',
    ),
    _singbox(
      'windows-arm64.zip',
      'a5f7c429fd35d258310f47ecd5a2ba94e1758dd41ae7ef2608072389010c3312',
    ),
  ],
};
