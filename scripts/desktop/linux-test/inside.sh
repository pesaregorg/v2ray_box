#!/bin/sh
# Runs in the container that run.sh starts.
set -e
mkdir /work /capable
cd /src
tar c --exclude=.dart_tool --exclude=build --exclude=example --exclude=.git . | tar x -C /work
cd /work
install -m 755 scripts/desktop/linux-test/resolvectl /usr/local/bin/

echo "== everything that changes nothing"
V2RAY_BOX_CORES_DIR=/cores flutter test test/platform/desktop

echo "== system proxy: GNOME, KDE 6"
export GSETTINGS_BACKEND=keyfile
V2RAY_BOX_PROXY_TEST=1 dbus-run-session -- \
  flutter test test/platform/desktop/system_settings_test.dart

echo "== tunnel, as root"
export V2RAY_BOX_TUN_TEST=1
V2RAY_BOX_CORES_DIR=/cores flutter test test/platform/desktop/tunnel_test.dart

echo "== tunnel, as a user: file capabilities, and sudo for the elevated part"
# The stand-in for resolvectl writes the file itself; the real one asks a
# service to do it, and may need the user's permission for that.
chmod 666 /etc/resolv.conf /dev/net/tun
echo 'tester ALL=(ALL) NOPASSWD: ALL' >/etc/sudoers.d/tester
cp /cores/xray /cores/sing-box /cores/libcronet.so /capable/
setcap cap_net_admin,cap_net_raw+ep /capable/xray
setcap cap_net_admin,cap_net_raw+ep /capable/sing-box
chown -R tester /work
su tester -c "export PATH=$PATH:/usr/sbin PUB_CACHE=/home/tester/pub V2RAY_BOX_CORES_DIR=/capable; cd /work && flutter test test/platform/desktop/tunnel_test.dart"
