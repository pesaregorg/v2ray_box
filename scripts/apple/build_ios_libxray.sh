#!/usr/bin/env bash
# Builds LibXray.xcframework (Xray-core) for iOS: a static framework that
# exports CGoInvoke and CGoFree.
set -euo pipefail

REPO="https://github.com/XTLS/libXray.git"
REF="v26.12.22"
MIN_IOS="15.0"
PROJECT_ROOT="$(pwd)"
OUT_DIR=""
SOURCE_DIR=""
KEEP_SOURCE=false

usage() {
  cat <<USAGE
Usage: build_ios_libxray.sh [options]

Builds LibXray.xcframework into <project-root>/ios/Frameworks/.

  --project-root <path>   Flutter app root (default: current directory)
  --out <dir>             Output directory (default: <project-root>/ios/Frameworks)
  --libxray-ref <ref>     libXray tag, branch or commit (default: $REF)
  --libxray-repo <url>    libXray repository (default: $REPO)
  --libxray-dir <path>    Use this checkout instead of cloning
  --keep-source           Keep the temporary clone
  -h, --help              Show this help

Needs Xcode and Go 1.21 or newer; the exact Go toolchain is downloaded by Go.
The Xray-core version is the one libXray pins in its go.mod.
CORE_GOPROXY overrides the Go module proxy used for the build.
USAGE
}

log() { printf '[libxray-ios] %s\n' "$*" >&2; }
err() { log "ERROR: $*"; exit 1; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --keep-source) KEEP_SOURCE=true; shift; continue ;;
  esac
  [[ $# -ge 2 ]] || err "Unknown option or missing value: $1"
  case "$1" in
    --project-root) PROJECT_ROOT="$2" ;;
    --out) OUT_DIR="$2" ;;
    --libxray-ref) REF="$2" ;;
    --libxray-repo) REPO="$2" ;;
    --libxray-dir) SOURCE_DIR="$(cd "$2" && pwd)" ;;
    *) err "Unknown option: $1" ;;
  esac
  shift 2
done

for cmd in git go xcodebuild xcrun lipo; do
  command -v "$cmd" >/dev/null || err "Missing required command: $cmd"
done
if [[ -z "$OUT_DIR" ]]; then
  [[ -f "$PROJECT_ROOT/pubspec.yaml" ]] || err "No pubspec.yaml in $PROJECT_ROOT (use --project-root or --out)"
  OUT_DIR="$PROJECT_ROOT/ios/Frameworks"
fi
mkdir -p "$OUT_DIR"
OUT_DIR="$(cd "$OUT_DIR" && pwd)"

WORK="$(mktemp -d)"
trap '[[ "$KEEP_SOURCE" == true ]] && log "Kept $WORK" || rm -rf "$WORK"' EXIT

if [[ -z "$SOURCE_DIR" ]]; then
  SOURCE_DIR="$WORK/libXray"
  log "Fetching $REPO $REF"
  git init -q "$SOURCE_DIR"
  git -C "$SOURCE_DIR" fetch -q --depth 1 "$REPO" "$REF"
  git -C "$SOURCE_DIR" checkout -q FETCH_HEAD
fi
[[ -f "$SOURCE_DIR/cgo_bridge/main.go" ]] || err "Not a libXray checkout: $SOURCE_DIR"

# Upstream tags and commits that go.sum pins can move or vanish in git while the
# module proxy still has them. go.sum verifies what it serves.
export GOPROXY="${CORE_GOPROXY:-https://proxy.golang.org,direct}"

# Same flags as libXray's build/app/apple_go.py, limited to iOS.
build_slice() { # sdk goarch arch
  local out="$WORK/$1-$3" min="-m$1-version-min=$MIN_IOS"
  local flags
  flags="-isysroot $(xcrun --sdk "$1" --show-sdk-path) $min -arch $3"
  log "Building $1 $3"
  (
    cd "$SOURCE_DIR"
    GOTOOLCHAIN=auto GOOS=ios GOARCH="$2" GOFLAGS="-tags=ios" CGO_ENABLED=1 \
      CC="xcrun --sdk $1 clang" CXX="xcrun --sdk $1 clang++" \
      CGO_CFLAGS="$flags" CGO_CXXFLAGS="$flags" CGO_LDFLAGS="$flags" \
      go build -trimpath -ldflags "-s -w -buildid=" -buildmode=c-archive \
      -o "$out/libXray.a" ./cgo_bridge
  )
}

make_framework() { # name platform archive...
  local fw="$WORK/$1/LibXray.framework" platform="$2"
  shift 2
  mkdir -p "$fw/Headers" "$fw/Modules"
  lipo -create "$@" -output "$fw/LibXray"
  cp "$WORK/iphoneos-arm64/libXray.h" "$fw/Headers/libXray.h"
  printf 'framework module LibXray {\n  umbrella header "libXray.h"\n  export *\n}\n' \
    >"$fw/Modules/module.modulemap"
  cat >"$fw/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>LibXray</string>
<key>CFBundleIdentifier</key><string>com.xtls.libxray</string>
<key>CFBundleName</key><string>LibXray</string>
<key>CFBundlePackageType</key><string>FMWK</string>
<key>CFBundleShortVersionString</key><string>${REF#v}</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleSupportedPlatforms</key><array><string>$platform</string></array>
<key>MinimumOSVersion</key><string>$MIN_IOS</string>
</dict></plist>
PLIST
}

build_slice iphoneos arm64 arm64
build_slice iphonesimulator arm64 arm64
build_slice iphonesimulator amd64 x86_64

make_framework device iPhoneOS "$WORK/iphoneos-arm64/libXray.a"
make_framework simulator iPhoneSimulator \
  "$WORK/iphonesimulator-arm64/libXray.a" "$WORK/iphonesimulator-x86_64/libXray.a"

rm -rf "$OUT_DIR/LibXray.xcframework"
xcodebuild -create-xcframework \
  -framework "$WORK/device/LibXray.framework" \
  -framework "$WORK/simulator/LibXray.framework" \
  -output "$OUT_DIR/LibXray.xcframework" >/dev/null
log "Saved $OUT_DIR/LibXray.xcframework"
