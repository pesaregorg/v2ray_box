#!/usr/bin/env bash
# Builds libxray.aar (Xray-core) for Android. See --help.
set -euo pipefail

LOG_TAG="libxray-android"
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

REPO="https://github.com/XTLS/libXray.git"
REF="v26.12.22"
# The golang.org/x/mobile version recorded in libXray's go.mod at REF.
export LIBXRAY_GOMOBILE_VERSION="${LIBXRAY_GOMOBILE_VERSION:-v0.0.0-20261210021432-8278c22f72ca}"

usage() {
  cat <<EOT
Usage: build_android_libxray.sh [options]

Builds XTLS/libXray and writes <project>/android/app/libs/libxray.aar.
Needs: git, go (the exact toolchain is downloaded automatically), python3,
unzip, a JDK, and the Android SDK with an NDK.

Options:
  --project-root <path>   Flutter app root (default: current directory)
  --libxray-ref <ref>     libXray tag, branch or commit (default: $REF)
  --libxray-repo <url>    libXray repository (default: $REPO)
  --libxray-dir <path>    Use a local libXray checkout; it is copied, not modified
  --android-abis <csv>    ABIs to build (default: $ANDROID_ABIS)
  --android-api <level>   Minimum API level (default: $ANDROID_API)
  --keep-source           Keep the temporary build directory
  -h, --help              Show this help
EOT
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --project-root) need_value "$@"; PROJECT_ROOT="$(cd "$2" && pwd)"; shift 2 ;;
    --libxray-ref) need_value "$@"; REF="$2"; shift 2 ;;
    --libxray-repo) need_value "$@"; REPO="$2"; shift 2 ;;
    --libxray-dir) need_value "$@"; SOURCE_DIR="$(cd "$2" && pwd)"; shift 2 ;;
    --android-abis) need_value "$@"; ANDROID_ABIS="${2// /}"; shift 2 ;;
    --android-api) need_value "$@"; ANDROID_API="$2"; shift 2 ;;
    --keep-source) KEEP_SOURCE=true; shift ;;
    -h|--help) usage; exit 0 ;;
    *) err "Unknown option: $1" ;;
  esac
done

require_cmd git go python3 unzip javac
[[ -f "$PROJECT_ROOT/pubspec.yaml" ]] || err "No pubspec.yaml in $PROJECT_ROOT"
target=""
for abi in $(abis); do target="$target,android/$(go_arch "$abi")"; done
export TARGET="${target#,}"
find_ndk
make_work_dir

src="$WORK_DIR/libXray"
fetch_source "$src" "$REPO" "$REF"

# Upstream always builds all four ABIs; build only the requested ones.
builder="$src/build/app/android.py"
perl -0pi -e 's/("-target",\s*)"android"/$1"$ENV{TARGET}"/' "$builder"
grep -q "\"$TARGET\"" "$builder" || err "Cannot set the target ABIs in $builder; libXray's build changed"

log "Building $TARGET"
(
  cd "$src"
  # Private GOBIN: a gomobile already installed by the user stays untouched.
  export GOBIN="$WORK_DIR/bin" LIBXRAY_ANDROID_API="$ANDROID_API"
  export PATH="$GOBIN:$PATH"
  python3 build/main.py android
) >&2
[[ -f "$src/libXray.aar" ]] || err "libXray.aar was not produced"

unzip -q "$src/libXray.aar" 'jni/*' -d "$WORK_DIR/aar"
for abi in $(abis); do
  [[ -f "$WORK_DIR/aar/jni/$abi/libgojni.so" ]] || err "$abi is missing in libXray.aar"
  check_16kb_alignment "$WORK_DIR/aar/jni/$abi/libgojni.so"
done

mkdir -p "$PROJECT_ROOT/android/app/libs"
cp -f "$src/libXray.aar" "$PROJECT_ROOT/android/app/libs/libxray.aar"
log "Saved: $PROJECT_ROOT/android/app/libs/libxray.aar"
