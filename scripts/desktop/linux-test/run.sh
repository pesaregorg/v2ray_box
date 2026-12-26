#!/bin/sh
# Runs the desktop tests on Linux in a container, with real tunnels: as root,
# as a user with sudo and file capabilities, and the system proxy tools.
#
# usage: run.sh <directory with the Linux xray, sing-box and libcronet.so>
#
# The directory is what "dart run v2ray_box:setup linux" writes to linux/cores.
# The container works on a copy of the package; nothing is written here.
set -eu
cores=$(cd "$1" && pwd)
here=$(cd "$(dirname "$0")" && pwd)
package=$(cd "$here/../../.." && pwd)
docker build -t v2ray-box-desktop-test "$here"
docker run --rm --cap-add NET_ADMIN --device /dev/net/tun \
  -v "$package:/src:ro" -v "$cores:/cores:ro" \
  v2ray-box-desktop-test sh /src/scripts/desktop/linux-test/inside.sh
