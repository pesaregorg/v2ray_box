#!/usr/bin/env bash
# Builds Libbox.xcframework (sing-box) for iOS with upstream's own build tool.
set -euo pipefail

REPO="https://github.com/SagerNet/sing-box.git"
REF="v1.14.11"
GO_TOOLCHAIN="go1.26.12"        # what sing-box v1.14.11 is released with
GOMOBILE_VERSION="v0.1.13"      # `make lib_install` of the same tag
PLATFORMS="ios,iossimulator"
PROJECT_ROOT="$(pwd)"
OUT_DIR=""
SOURCE_DIR=""
KEEP_SOURCE=false

usage() {
  cat <<USAGE
Usage: build_ios_libsingbox.sh [options]

Builds Libbox.xcframework into <project-root>/ios/Frameworks/.

  --project-root <path>   Flutter app root (default: current directory)
  --out <dir>             Output directory (default: <project-root>/ios/Frameworks)
  --singbox-ref <ref>     sing-box tag, branch or commit (default: $REF)
  --singbox-repo <url>    sing-box repository (default: $REPO)
  --singbox-dir <path>    Use this checkout instead of cloning
  --platform <list>       gomobile targets (default: $PLATFORMS)
  --go-toolchain <ver>    GOTOOLCHAIN for the build (default: $GO_TOOLCHAIN)
  --keep-source           Keep the temporary clone
  -h, --help              Show this help

Needs Xcode and Go 1.21 or newer; the exact Go toolchain is downloaded by Go.
gomobile is installed into a temporary directory, never into ~/go/bin.
CORE_GOPROXY overrides the Go module proxy used for the build.
USAGE
}

log() { printf '[libsingbox-ios] %s\n' "$*" >&2; }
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
    --singbox-ref) REF="$2" ;;
    --singbox-repo) REPO="$2" ;;
    --singbox-dir) SOURCE_DIR="$(cd "$2" && pwd)" ;;
    --platform) PLATFORMS="${2// /}" ;;
    --go-toolchain) GO_TOOLCHAIN="$2" ;;
    *) err "Unknown option: $1" ;;
  esac
  shift 2
done

for cmd in git go xcodebuild; do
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
  SOURCE_DIR="$WORK/src/sing-box"
  log "Fetching $REPO $REF"
  git init -q "$SOURCE_DIR"
  git -C "$SOURCE_DIR" fetch -q --depth 1 "$REPO" "$REF"
  git -C "$SOURCE_DIR" checkout -q FETCH_HEAD
  # The tag gives the core its version string.
  [[ "$REF" != v* ]] || git -C "$SOURCE_DIR" tag -f "$REF" >/dev/null
fi
[[ -f "$SOURCE_DIR/cmd/internal/build_libbox/main.go" ]] || err "Not a sing-box checkout: $SOURCE_DIR"

# upstream's tool looks for gomobile in $GOPATH/bin, so give it a private
# GOPATH and share only the module cache.
GOMODCACHE="$(go env GOMODCACHE)"
export GOMODCACHE GOPATH="$WORK/gopath" GOTOOLCHAIN="$GO_TOOLCHAIN"
export GOBIN="$GOPATH/bin"
# Upstream rebases its forks, so pinned commits (cronet-go) can vanish from git
# while the module proxy still has them. go.sum verifies what it serves.
export GOPROXY="${CORE_GOPROXY:-https://proxy.golang.org,direct}"
export PATH="$GOBIN:$PATH"
cd "$SOURCE_DIR"
log "Installing sagernet/gomobile $GOMOBILE_VERSION into a private GOBIN"
go install "github.com/sagernet/gomobile/cmd/gomobile@$GOMOBILE_VERSION"
go install "github.com/sagernet/gomobile/cmd/gobind@$GOMOBILE_VERSION"

log "Building ($PLATFORMS); this takes several minutes"
go run ./cmd/internal/build_libbox -target apple -platform "$PLATFORMS"

# The tool moves its output into a sibling sing-box-for-apple when there is one.
BUILT="$SOURCE_DIR/Libbox.xcframework"
[[ -d "$BUILT" ]] || BUILT="$SOURCE_DIR/../sing-box-for-apple/Libbox.xcframework"
[[ -d "$BUILT" ]] || err "The build finished without a Libbox.xcframework"
rm -rf "$OUT_DIR/Libbox.xcframework"
cp -R "$BUILT" "$OUT_DIR/"
log "Saved $OUT_DIR/Libbox.xcframework"
