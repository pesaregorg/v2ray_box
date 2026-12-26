#!/usr/bin/env bash
# Builds the sing-box executable for Android as libsingbox.so. See --help.
set -euo pipefail

LOG_TAG="libsingbox-android"
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

REPO="https://github.com/SagerNet/sing-box.git"
REF="v1.14.11"
TAGS=""

usage() {
  cat <<EOT
Usage: build_android_libsingbox.sh [options]

Builds SagerNet/sing-box and writes
<project>/android/app/src/main/jniLibs/<abi>/libsingbox.so.
Needs: git, go (the exact toolchain is downloaded automatically) and the
Android SDK with an NDK.

Options:
  --project-root <path>   Flutter app root (default: current directory)
  --singbox-ref <ref>     sing-box tag, branch or commit (default: $REF)
  --singbox-repo <url>    sing-box repository (default: $REPO)
  --singbox-dir <path>    Use a local sing-box checkout; it is copied, not modified
  --android-abis <csv>    ABIs to build (default: $ANDROID_ABIS)
  --android-api <level>   Minimum API level (default: $ANDROID_API)
  --tags <csv>            Build tags (default: sing-box's own Android release tags)
  --keep-source           Keep the temporary build directory
  -h, --help              Show this help
EOT
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --project-root) need_value "$@"; PROJECT_ROOT="$(cd "$2" && pwd)"; shift 2 ;;
    --singbox-ref) need_value "$@"; REF="$2"; shift 2 ;;
    --singbox-repo) need_value "$@"; REPO="$2"; shift 2 ;;
    --singbox-dir) need_value "$@"; SOURCE_DIR="$(cd "$2" && pwd)"; shift 2 ;;
    --android-abis) need_value "$@"; ANDROID_ABIS="${2// /}"; shift 2 ;;
    --android-api) need_value "$@"; ANDROID_API="$2"; shift 2 ;;
    --tags) need_value "$@"; TAGS="${2// /}"; shift 2 ;;
    --keep-source) KEEP_SOURCE=true; shift ;;
    -h|--help) usage; exit 0 ;;
    *) err "Unknown option: $1" ;;
  esac
done

require_cmd git go
[[ -f "$PROJECT_ROOT/pubspec.yaml" ]] || err "No pubspec.yaml in $PROJECT_ROOT"
for abi in $(abis); do go_arch "$abi" >/dev/null; done
find_ndk
make_work_dir

src="$WORK_DIR/sing-box"
fetch_source "$src" "$REPO" "$REF"

version="$REF"
if [[ -n "$SOURCE_DIR" ]]; then
  version="$(git -C "$src" describe --tags --always 2>/dev/null || echo unknown)"
fi
version="${version#v}"
if [[ -z "$TAGS" ]]; then
  [[ -f "$src/release/DEFAULT_BUILD_TAGS_OTHERS" ]] || err "No default build tags in this sing-box version; pass --tags"
  TAGS="$(tr -d '[:space:]' <"$src/release/DEFAULT_BUILD_TAGS_OTHERS")"
fi
ldflags="-X github.com/sagernet/sing-box/constant.Version=$version -s -w -buildid= -checklinkname=0"
[[ -f "$src/release/LDFLAGS" ]] && ldflags="$ldflags $(cat "$src/release/LDFLAGS")"
ldflags="$ldflags -linkmode external -extldflags=-Wl,-z,max-page-size=16384"

for abi in $(abis); do
  case "$abi" in
    arm64-v8a) triple=aarch64-linux-android ;;
    armeabi-v7a) triple=armv7a-linux-androideabi ;;
    x86_64) triple=x86_64-linux-android ;;
    x86) triple=i686-linux-android ;;
  esac
  out="$WORK_DIR/$abi/libsingbox.so"
  log "Building sing-box $version for $abi"
  (
    cd "$src"
    export CGO_ENABLED=1 GOOS=android GOARCH="$(go_arch "$abi")"
    export CC="$NDK_BIN/${triple}${ANDROID_API}-clang" CXX="$NDK_BIN/${triple}${ANDROID_API}-clang++"
    [[ "$abi" == armeabi-v7a ]] && export GOARM=7
    go build -trimpath -buildvcs=false -tags "$TAGS" -ldflags "$ldflags" -o "$out" ./cmd/sing-box
  )
  check_16kb_alignment "$out"
  dest="$PROJECT_ROOT/android/app/src/main/jniLibs/$abi"
  mkdir -p "$dest"
  install -m 755 "$out" "$dest/libsingbox.so"
  log "Saved: $dest/libsingbox.so"
done
