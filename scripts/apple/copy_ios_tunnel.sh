#!/usr/bin/env bash
# Copies the packet tunnel extension sources of this package into a Flutter app.
# Run it again after every upgrade of v2ray_box: app and extension must match.
set -euo pipefail

usage() {
  cat <<'USAGE'
Usage: copy_ios_tunnel.sh [--project-root <path>] <xray|singbox|aux>...

  xray      ios/XrayTunnel/     sources of the extension that links LibXray
  singbox   ios/SingboxTunnel/  sources of the extension that links Libbox
  aux       ios/Runner/V2rayBoxAux/  optional: sing-box inside the app, for
            real-delay ping and config validation

An extension runs one engine; an app with both needs two extension targets.
Info.plist and the entitlements file are only written when they do not exist.
USAGE
}

ROOT="$(pwd)"
PARTS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --project-root) ROOT="${2:?missing path}"; shift 2 ;;
    xray|singbox|aux) PARTS+=("$1"); shift ;;
    -h|--help) usage; exit 0 ;;
    *) usage >&2; exit 1 ;;
  esac
done
[[ ${#PARTS[@]} -gt 0 ]] || { usage >&2; exit 1; }
[[ -d "$ROOT/ios" ]] || { echo "No ios/ directory in $ROOT" >&2; exit 1; }

PACKAGE="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SRC="$PACKAGE/ios/PacketTunnel"

copy_tunnel() { # directory, engine-specific sources...
  local out="$ROOT/ios/$1" name
  shift
  mkdir -p "$out"
  cp "$PACKAGE/ios/v2ray_box/Sources/v2ray_box/TunnelShared.swift" "$out/"
  for name in TunnelProvider.swift TunnelNetworkSettings.swift PrivacyInfo.xcprivacy "$@"; do
    cp "$SRC/$name" "$out/"
  done
  for name in Info.plist PacketTunnel.entitlements; do
    [[ -e "$out/$name" ]] || cp "$SRC/$name" "$out/"
  done
  echo "Copied to $out"
}

for part in "${PARTS[@]}"; do
  case "$part" in
    xray) copy_tunnel XrayTunnel XrayTunnel.swift ;;
    singbox) copy_tunnel SingboxTunnel SingboxTunnel.swift LibboxPlatform.swift ;;
    aux)
      mkdir -p "$ROOT/ios/Runner/V2rayBoxAux"
      cp "$SRC/LibboxAuxCore.swift" "$SRC/LibboxPlatform.swift" "$ROOT/ios/Runner/V2rayBoxAux/"
      echo "Copied to $ROOT/ios/Runner/V2rayBoxAux"
      ;;
  esac
done
