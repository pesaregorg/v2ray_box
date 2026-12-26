# Shared helpers for the Android core build scripts. Sourced, not executed.

ANDROID_API=24                       # the plugin's minSdk
ANDROID_ABIS="arm64-v8a,x86_64"
PROJECT_ROOT="$(pwd)"
SOURCE_DIR=""
KEEP_SOURCE=false
WORK_DIR=""

# The module proxy keeps the exact bytes go.sum was written for, even after an
# upstream tag moves (golang.zx2c4.com/wireguard/windows v1.1.1 did). Go still
# verifies every download against go.sum.
export GOPROXY="${GOPROXY:-https://proxy.golang.org,direct}"
export GOTOOLCHAIN="${GOTOOLCHAIN:-auto}"

log() { printf '[%s] %s\n' "$LOG_TAG" "$*" >&2; }
err() { printf '[%s] ERROR: %s\n' "$LOG_TAG" "$*" >&2; exit 1; }

require_cmd() {
  local cmd
  for cmd in "$@"; do
    command -v "$cmd" >/dev/null 2>&1 || err "Missing required command: $cmd"
  done
}

need_value() { [[ $# -ge 2 && -n "$2" ]] || err "Missing value for $1"; }

go_arch() {
  case "$1" in
    arm64-v8a) echo arm64 ;;
    armeabi-v7a) echo arm ;;
    x86_64) echo amd64 ;;
    x86) echo 386 ;;
    *) err "Invalid ABI: $1 (allowed: arm64-v8a, armeabi-v7a, x86_64, x86)" ;;
  esac
}

abis() { printf '%s\n' "${ANDROID_ABIS//,/ }"; }

make_work_dir() {
  WORK_DIR="$(mktemp -d)"
  trap cleanup EXIT
}

cleanup() {
  if [[ "$KEEP_SOURCE" == true ]]; then
    log "Kept: $WORK_DIR"
  else
    chmod -R u+w "$WORK_DIR" 2>/dev/null || true
    rm -rf "$WORK_DIR"
  fi
}

# Puts the source in $1. A local directory is copied, so it is never modified.
fetch_source() {
  local dest="$1" repo="$2" ref="$3"
  if [[ -n "$SOURCE_DIR" ]]; then
    [[ -f "$SOURCE_DIR/go.mod" ]] || err "Not a Go source directory: $SOURCE_DIR"
    log "Copying $SOURCE_DIR"
    cp -R "$SOURCE_DIR" "$dest"
    return
  fi
  log "Fetching $repo @ $ref"
  git init -q "$dest"
  git -C "$dest" fetch -q --depth 1 "$repo" "$ref" || err "Cannot fetch $ref from $repo"
  git -C "$dest" checkout -q FETCH_HEAD
}

# Sets ANDROID_HOME, ANDROID_NDK_HOME and NDK_BIN. Uses the environment when
# set, otherwise the newest NDK of the default SDK location.
find_ndk() {
  if [[ -z "${ANDROID_HOME:-}" ]]; then
    local sdk
    for sdk in "${ANDROID_SDK_ROOT:-}" "$HOME/Library/Android/sdk" "$HOME/Android/Sdk"; do
      [[ -n "$sdk" && -d "$sdk" ]] && ANDROID_HOME="$sdk" && break
    done
  fi
  [[ -n "${ANDROID_HOME:-}" ]] || err "Android SDK not found. Set ANDROID_HOME."
  if [[ -z "${ANDROID_NDK_HOME:-}" ]]; then
    local newest
    newest="$(ls "$ANDROID_HOME/ndk" 2>/dev/null | sort -t. -k1,1n -k2,2n -k3,3n | tail -n 1)"
    [[ -n "$newest" ]] || err "Android NDK not found. Install one or set ANDROID_NDK_HOME."
    ANDROID_NDK_HOME="$ANDROID_HOME/ndk/$newest"
  fi
  NDK_BIN="$(ls -d "$ANDROID_NDK_HOME"/toolchains/llvm/prebuilt/*/bin 2>/dev/null | head -n 1)"
  [[ -x "$NDK_BIN/clang" ]] || err "Invalid NDK: $ANDROID_NDK_HOME"
  export ANDROID_HOME ANDROID_NDK_HOME
  log "NDK: $ANDROID_NDK_HOME"
}

# Android 15 devices with 16 KB pages refuse libraries aligned to less.
check_16kb_alignment() {
  local so="$1" align
  align="$("$NDK_BIN/llvm-readobj" --program-headers "$so" | awk '
    /Type: PT_LOAD/ {load=1; next}
    load && /Alignment:/ {print $2; load=0}' | sort -n | head -n 1)"
  [[ -n "$align" ]] || err "Cannot read the PT_LOAD alignment of $so"
  [[ "$align" -ge 16384 ]] || err "$so is aligned to $align bytes, 16384 needed"
  log "$(basename "$(dirname "$so")"): PT_LOAD alignment $align"
}
