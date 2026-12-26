#!/usr/bin/env python3
"""End-to-end check of the Android platform layer on an emulator.

Needs: the harness APK (flutter build apk --debug -t lib/dev/android_harness.dart
in example/), a running emulator, and .cores/darwin-arm64/xray on this machine.

  scripts/android/e2e.py --apk <harness.apk> --xray <path> [--only name,name]

A proxy server runs here. Its Xray sends 192.0.2.0/24 (TEST-NET, unreachable
anywhere else) to a local web server, so a reply from there proves that the
request travelled through the tunnel; the server's access log confirms it.
"""
import argparse, http.server, json, os, re, subprocess, sys, tempfile, threading, time, traceback, urllib.request, uuid

PKG = "io.github.pesaregorg.v2ray_box_example"
SERVICE = "io.github.pesaregorg.v2ray_box.service"
UUID = "5783a3e7-e373-51cd-8642-c83782b807c5"
HOST = "10.0.2.2"  # this machine, seen from the emulator
VLESS, WEB = 21001, 21080
SOCKS, HTTP, MIXED, METRICS, CLASH = 20808, 20809, 20810, 20811, 20812
TARGET = "192.0.2.1"
SDK = os.environ.get("ANDROID_HOME", os.path.expanduser("~/Library/Android/sdk"))
ADB = f"{SDK}/platform-tools/adb"


def adb(*args, check=True, timeout=60):
    r = subprocess.run([ADB, *args], capture_output=True, text=True, timeout=timeout)
    if check and r.returncode:
        raise RuntimeError(f"adb {args}: {r.stderr or r.stdout}")
    return r.stdout.strip()


def shell(command, check=False, timeout=60):
    return adb("shell", command, check=check, timeout=timeout)


def call(command, _timeout=60, **args):
    request = urllib.request.Request(f"http://127.0.0.1:9999/{command}", json.dumps(args).encode())
    reply = json.load(urllib.request.urlopen(request, timeout=_timeout))
    if "ok" in reply:
        return reply["ok"]
    raise PlatformError(reply["code"], reply["message"])


class PlatformError(Exception):
    @property
    def code(self):
        return self.args[0]


def wait(condition, what, timeout=20):
    end = time.time() + timeout
    while time.time() < end:
        value = condition()
        if value:
            return value
        time.sleep(0.2)
    raise AssertionError(f"timeout: {what}")


def wait_status(status, timeout=20):
    wait(lambda: call("status") == status, f"status {status}", timeout)


# --- the server side -------------------------------------------------------

SERVER = {
    "log": {"loglevel": "warning", "access": ""},
    "inbounds": [{
        "port": VLESS, "listen": "127.0.0.1", "protocol": "vless", "tag": "in",
        "settings": {"clients": [{"id": UUID}], "decryption": "none"},
    }],
    "outbounds": [
        {"protocol": "freedom", "tag": "direct", "settings": {"finalRules": [{"action": "allow"}]}},
        {"protocol": "freedom", "tag": "web",
         "settings": {"redirect": f"127.0.0.1:{WEB}", "finalRules": [{"action": "allow"}]}},
    ],
    "routing": {"rules": [{"ip": ["192.0.2.0/24"], "outboundTag": "web"}]},
}


class Web(http.server.BaseHTTPRequestHandler):
    hits = 0

    def do_GET(self):
        Web.hits += 1
        if self.path == "/stream":  # 400 KB/s until the client leaves
            self.send_response(200)
            self.end_headers()
            try:
                while True:
                    self.wfile.write(b"x" * 20_000)
                    time.sleep(0.05)
            except OSError:
                return
        body = b"through-the-tunnel"
        self.send_response(200)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *args):
        pass


class Server:
    def __init__(self, xray):
        web = http.server.ThreadingHTTPServer(("127.0.0.1", WEB), Web)
        threading.Thread(target=web.serve_forever, daemon=True).start()
        self.log = tempfile.NamedTemporaryFile("r", suffix=".log")
        self.process = subprocess.Popen([xray, "run", "-c", "stdin:"], stdin=subprocess.PIPE,
                                        stdout=open(self.log.name, "w"), stderr=subprocess.STDOUT)
        self.process.stdin.write(json.dumps(SERVER).encode())
        self.process.stdin.close()
        time.sleep(1.5)
        assert self.process.poll() is None, open(self.log.name).read()

    def new_lines(self):
        """Access log lines since the last call."""
        time.sleep(0.3)
        return [line for line in self.log.read().splitlines() if "accepted" in line]


# --- hand-written client configs -------------------------------------------

def xray_config(vpn, port=VLESS):
    inbounds = [
        {"tag": "socks-in", "protocol": "socks", "listen": "127.0.0.1", "port": SOCKS, "settings": {"udp": True}},
        {"tag": "http-in", "protocol": "http", "listen": "127.0.0.1", "port": HTTP},
    ]
    if vpn:
        inbounds.append({"tag": "tun-in", "protocol": "tun", "settings": {"name": "xray0", "mtu": 1500}})
    return json.dumps({
        "env": {"libxray.conntrack": "true"},
        "log": {"loglevel": "info"},
        "inbounds": inbounds,
        "outbounds": [
            {"tag": "proxy", "protocol": "vless", "settings": {
                "address": HOST, "port": port, "id": UUID, "encryption": "none"}},
            {"tag": "direct", "protocol": "freedom"},
        ],
        "stats": {}, "metrics": {"listen": f"127.0.0.1:{METRICS}"},
        "policy": {"system": {"statsOutboundUplink": True, "statsOutboundDownlink": True}},
    })


def singbox_config(port=MIXED):
    return json.dumps({
        "log": {"level": "info"},
        "dns": {"servers": [{"type": "tcp", "tag": "remote", "server": "1.1.1.1", "detour": "proxy"}]},
        "inbounds": [{"type": "mixed", "tag": "mixed-in", "listen": "127.0.0.1", "listen_port": port}],
        "outbounds": [
            {"type": "vless", "tag": "proxy", "server": HOST, "server_port": VLESS, "uuid": UUID},
            {"type": "direct", "tag": "direct"},
        ],
        "route": {"rules": [{"action": "sniff"}, {"protocol": "dns", "action": "hijack-dns"}], "final": "proxy"},
        "experimental": {"clash_api": {"external_controller": f"127.0.0.1:{CLASH}", "secret": "s3cret"}},
    })


BRIDGE = json.dumps({
    "log": {"loglevel": "warning"},
    "inbounds": [{"tag": "tun-in", "protocol": "tun", "settings": {"name": "xray0", "mtu": 1500}}],
    "outbounds": [{"tag": "proxy", "protocol": "socks", "settings": {"address": "127.0.0.1", "port": MIXED}}],
})


def request(engine, mode, **extra):
    vpn = mode == "vpn"
    r = {"engine": engine, "mode": mode, "name": f"{engine} {mode}", "session": f"session-{engine}-{mode}"}
    if engine == "xray":
        r |= {"config": xray_config(vpn), "localProxy": {"socksPort": SOCKS, "httpPort": HTTP},
              "stats": {"type": "xray", "address": f"127.0.0.1:{METRICS}"}}
    else:
        r |= {"config": singbox_config(), "localProxy": {"mixedPort": MIXED},
              "stats": {"type": "clash", "address": f"127.0.0.1:{CLASH}", "secret": "s3cret"}}
        if vpn:
            r["bridgeConfig"] = BRIDGE
    if vpn:
        r["tun"] = {}
    return r | extra


def aux_config(engine, port):
    if engine == "singbox":
        config = json.loads(singbox_config(port))
        del config["experimental"]
        return json.dumps(config)
    config = json.loads(xray_config(False))
    config["inbounds"] = [{"tag": "test-in-0", "protocol": "http", "listen": "127.0.0.1", "port": port}]
    for key in ("stats", "metrics", "policy"):
        del config[key]
    return json.dumps(config)


# --- traffic ---------------------------------------------------------------

def shell_get(host=TARGET, path="/", port=80):
    """HTTP from another UID (adb's shell), which only reaches TARGET through the tunnel."""
    return shell(f"printf 'GET {path} HTTP/1.0\\r\\nHost: {host}\\r\\n\\r\\n' | timeout 6 nc -w 5 {host} {port}")


def app_get(port, url=f"http://{TARGET}/"):
    return call("fetch", url=url, proxy=f"127.0.0.1:{port}")


def tunneled():
    return "through-the-tunnel" in shell_get()


def tunneled_soon(expected=True):
    """Android moves other apps to a replaced tunnel within a moment."""
    started = time.time()
    while tunneled() != expected:
        if time.time() - started > 8:
            return not expected
    return expected


def connect(r, **kw):
    call("events")
    call("start", **r)
    wait_status("started", **kw)


def disconnect():
    call("stop")
    wait_status("stopped")


# --- tests -----------------------------------------------------------------

TESTS = {}


def test(f):
    TESTS[f.__name__] = f
    return f


@test
def info(server):
    i = call("info")
    print("   ", i)
    assert i["xray"]["version"] == "26.12.22" and i["singbox"]["version"] == "1.14.11"
    assert set(i["capabilities"]) == {"vpn", "per_app", "proxy", "aux_xray", "aux_singbox"}
    print("    data dir:", call("data_dir"))


def vpn(server, engine):
    assert not tunneled(), "TARGET is reachable without a tunnel"
    server.new_lines()
    connect(request(engine, "vpn"))
    assert tunneled_soon(), "no reply through the tunnel"
    lines = server.new_lines()
    assert any(TARGET in line for line in lines), lines
    print("    server:", next(line for line in lines if TARGET in line))
    # UDP and DNS from another UID, by the system resolver over the tunnel. The
    # random name keeps its cache out of the way.
    shell(f"ping -c 1 -W 2 {uuid.uuid4().hex}.example.com")
    assert "PING" in shell("ping -c 1 -W 2 one.one.one.one"), "DNS does not work"
    # sing-box keeps one DNS connection open, so it may be among the first lines.
    dns = [line for line in lines + server.new_lines() if ":53 " in line]
    assert dns, "no DNS query reached the server"
    print("    server:", dns[0])
    assert call("session") == f"session-{engine}-vpn"
    disconnect()
    assert not tunneled(), "the tunnel is still up after stop"


@test
def xray_vpn(server):
    vpn(server, "xray")


@test
def singbox_vpn(server):
    vpn(server, "singbox")


def proxy(server, engine, port):
    server.new_lines()
    connect(request(engine, "proxy"))
    assert app_get(port)[1] == "through-the-tunnel"
    assert not tunneled(), "proxy mode must not create a tunnel"
    assert "tun0" not in shell("ip addr"), "proxy mode created an interface"
    print("    server:", server.new_lines()[0])
    disconnect()


@test
def xray_proxy(server):
    proxy(server, "xray", HTTP)


@test
def singbox_proxy(server):
    proxy(server, "singbox", MIXED)


@test
def stats(server):
    for engine in ("xray", "singbox"):
        call("reset_traffic")
        connect(request(engine, "vpn"))
        assert tunneled_soon()
        call("events")
        shell(f"printf 'GET /stream HTTP/1.0\\r\\n\\r\\n' | timeout 14 nc {TARGET} 80 > /dev/null")
        samples = [e for e in call("events") if e["type"] == "stats"]
        gaps = [(b["at"] - a["at"]) for a, b in zip(samples, samples[1:])]
        downs = [s["data"][1] for s in samples]
        totals = [s["data"][3] for s in samples]
        assert samples, "no stats"
        print(f"    {engine}: {len(samples)} samples, gaps {min(gaps)}..{max(gaps)} ms, down {downs}")
        assert 11 <= len(samples) <= 15 and max(gaps) < 1600
        assert all(d > 200_000 for d in downs[2:-2]), "a zero sample under steady load"
        assert totals == sorted(totals) and totals[-1] > 300000
        up, down = call("traffic")
        assert down >= totals[-1] * 0.8, (down, totals[-1])
        disconnect()


@test
def silence_after_stop(server):
    shell("setprop log.tag.v2ray_box VERBOSE")
    for engine in ("xray", "singbox"):
        connect(request(engine, "vpn"))
        time.sleep(3)
        disconnect()
        time.sleep(1)
        polls = adb("logcat", "-d", "-s", "v2ray_box:V").count("Stats poll")
        adb("logcat", "-c")
        call("events")
        time.sleep(5)
        after = adb("logcat", "-d", "-s", "v2ray_box:V").count("Stats poll")
        events = [e for e in call("events") if e["type"] == "stats"]
        print(f"    {engine}: {polls} polls while connected, {after} in 5 s after stop")
        assert polls and not after and not events
    ports = shell("cat /proc/net/tcp /proc/net/tcp6 | grep ' 0A '")
    assert not any(f":{p:04X} " in ports for p in (SOCKS, HTTP, MIXED, METRICS, CLASH)), "a core port is still open"
    assert "libsingbox" not in shell("ps -A -o ARGS"), "sing-box is still running"


@test
def private_files(server):
    external = f"/storage/emulated/0/Android/data/{PKG}/files"
    call("setup")
    shell(f"rm -r {external}")
    for engine in ("xray", "singbox"):
        connect(request(engine, "vpn"))
        assert "No such file" in shell(f"ls {external} 2>&1"), "something on external storage"
        disconnect()
    print("    state:", shell(f"run-as {PKG} find no_backup/v2ray_box -type f -exec ls -l {{}} +"))


@test
def aux_while_connected(server):
    for main in ("xray", "singbox"):
        connect(request(main, "vpn"))
        for engine in ("xray", "singbox"):
            server.new_lines()
            started = time.time()
            handle = call("start_aux", engine=engine, config=aux_config(engine, 23000))
            took = int((time.time() - started) * 1000)
            try:
                call("start_aux", engine=engine, config=aux_config(engine, 23001))
                raise AssertionError("a second auxiliary core was accepted")
            except PlatformError as e:
                assert e.code == "busy", e
            reply = app_get(23000)
            assert reply[1] == "through-the-tunnel" and server.new_lines()
            print(f"    main {main}, aux {engine}: up in {took} ms, request {reply[2]} ms")
            call("stop_aux", handle=handle)
            try:
                app_get(23000)
                raise AssertionError("the auxiliary port is still open")
            except PlatformError:
                pass
            assert tunneled(), "the main connection broke"
        disconnect()
    handle = call("start_aux", engine="xray", config=aux_config("xray", 23000))
    assert app_get(23000)[1] == "through-the-tunnel"
    call("stop_aux", handle=handle)
    print("    also works while disconnected")


@test
def validate(server):
    connect(request("xray", "vpn"))
    for engine, good, bad in (("xray", xray_config(False), '{"outbounds":[{"protocol":"nope"}]}'),
                              ("singbox", singbox_config(), '{"outbounds":[{"type":"nope"}]}')):
        assert call("validate", engine=engine, config=good) == ""
        error = call("validate", engine=engine, config=bad)
        assert error
        print(f"    {engine}: {error[:150]}")
    disconnect()


@test
def failures(server):
    """A bad config, a busy port and a crash end in `stopped` with the right alert."""
    def expect(code, r):
        call("events")
        call("start", **r)
        wait(lambda: [e for e in (seen.extend(call("events")) or seen) if e["type"] == "alert"], "alert")
        wait_status("stopped")
        seen.extend(call("events"))
        alerts = [e["data"] for e in seen if e["type"] == "alert"]
        states = [e["data"] for e in seen if e["type"] == "status"]
        print(f"    {alerts[0][0]}: {str(alerts[0][1])[:130]}  {states}")
        assert alerts[0][0] == code and "started" not in states and states[-1] == "stopped"

    seen = []
    expect("invalid_config", request("xray", "vpn", config='{"outbounds":[{"protocol":"nope"}]}'))
    seen = []
    expect("invalid_config", request("xray", "vpn", config="not json"))
    seen = []
    expect("invalid_config", request("singbox", "vpn", config='{"outbounds":[{"type":"nope"}]}'))
    handle = call("start_aux", engine="singbox", config=aux_config("singbox", HTTP))
    seen = []
    expect("start_failed", request("xray", "proxy"))
    call("stop_aux", handle=handle)

    connect(request("singbox", "vpn"))
    call("events")
    shell(f"run-as {PKG} pkill -9 -f libsingbox.so")
    wait_status("stopped")
    alerts = [e["data"] for e in call("events") if e["type"] == "alert"]
    print("    after kill -9:", alerts)
    assert alerts and alerts[0][0] == "core_crashed"
    assert "tun0" not in shell("ip addr")


@test
def replace_and_race(server):
    connect(request("xray", "vpn"))
    for r in (request("singbox", "vpn"), request("singbox", "proxy"), request("xray", "vpn")):
        call("events")
        call("start", **r)
        wait_status("started")
        states = [e["data"] for e in call("events") if e["type"] == "status"]
        print(f"    -> {r['name']}: {states}")
        assert states == ["starting", "started"], states
        if r["mode"] == "vpn":
            started = time.time()
            assert tunneled_soon()
            print(f"       traffic after {time.time() - started:.1f} s")
    for engine in ("xray", "singbox"):  # stop right after start, before anything is up
        call("start", **request(engine, "vpn"))
        call("stop")
        wait_status("stopped")
        time.sleep(2)
        assert call("status") == "stopped" and "tun0" not in shell("ip addr")
    for _ in range(5):
        call("start", **request("xray", "vpn"))
        call("start", **request("singbox", "vpn"))
    wait_status("started")
    assert tunneled_soon() and call("session") == "session-singbox-vpn"
    disconnect()
    print("    stop during start and ten starts in a row: fine")


@test
def per_app(server):
    shell_app = "com.android.shell"  # adb shell runs under its UID
    for engine in ("xray", "singbox"):
        for mode, packages, expected in (
            ("include", [shell_app], True),
            ("include", ["com.android.settings"], False),
            ("exclude", [shell_app], False),
            ("exclude", ["com.android.settings", "not.installed"], True),
            ("include", [], True),
        ):
            connect(request(engine, "vpn", perApp={"mode": mode, "packages": packages}))
            result = tunneled_soon(expected)
            print(f"    {engine} {mode} {packages}: shell in tunnel = {result}")
            assert result == expected
    disconnect()


@test
def engine_restart(server):
    connect(request("xray", "vpn"))
    pid, engine = shell(f"pidof {PKG}"), call("engine_id")
    # Finishes the activity, and with it the Flutter engine, then opens a new one.
    shell(f"am start -n {PKG}/.MainActivity --activity-clear-task")
    wait(lambda: harness_alive() not in (None, engine), "a new Flutter engine", 40)
    assert shell(f"pidof {PKG}") == pid, "the process was restarted"
    events = wait(lambda: call("events"), "events of the new engine")
    print("    same process", pid, "- first event of the new engine:", events[0]["type"], events[0]["data"])
    assert events[0]["type"] == "status" and events[0]["data"] == "started"
    assert call("session") == "session-xray-vpn" and tunneled()
    time.sleep(2)
    assert any(e["type"] == "stats" for e in call("events"))
    disconnect()


@test
def network_change(server):
    for engine in ("xray", "singbox"):
        adb("logcat", "-c")
        connect(request(engine, "vpn"))
        time.sleep(3)
        assert tunneled_soon()
        assert "Default network changed" not in adb("logcat", "-d", "-s", "v2ray_box:V"), "took the tunnel for the network"
        shell("svc wifi disable")
        try:
            wait(lambda: "Default network changed" in adb("logcat", "-d", "-s", "v2ray_box:V"), "network change", 30)
            wait(tunneled, "the tunnel over the new network")
        finally:
            shell("svc wifi enable")
        log = [l.split(": ", 1)[1] for l in adb("logcat", "-d", "-s", "v2ray_box:V").splitlines()
               if "resetConnections" in l or "network" in l]
        print(f"    {engine}: {log}")
        assert not any("resetConnections:" in l or "reset:" in l for l in log), log
        assert call("status") == "started"
        time.sleep(4)
        assert tunneled()
        disconnect()


@test
def settings_and_apps(server):
    call("write", key="k", value="سلام")
    assert call("read", key="k") == "سلام"
    call("write", key="k", value=None)
    assert call("read", key="k") is None
    apps = call("apps")
    assert any(a["package-name"] == "com.android.settings" for a in apps)
    icon = call("icon", package="com.android.settings")
    print(f"    {len(apps)} apps, icon {len(icon)} bytes")
    call("clear_logs")
    assert call("logs") == []
    connect(request("singbox", "proxy"))
    app_get(MIXED)
    disconnect()
    connect(request("xray", "proxy"))
    app_get(HTTP)
    disconnect()
    logs = call("logs")
    print("    logs:", len(logs), "|", logs[1][:90], "|", next(l for l in logs if "[Info]" in l)[:90])
    assert len(logs) <= 500


@test
def tile_and_notification(server):
    call("setup", quickSettingsTile=True)
    connect(request("xray", "vpn"))
    note = shell(f"dumpsys notification --noredact | grep -A60 'pkg={PKG}' | grep -E 'android.title=|android.text=|actions='")
    print("    notification:", " ".join(note.split()))
    disconnect()
    tile = f"{PKG}/{SERVICE}.ToggleTileService"
    shell(f"cmd statusbar add-tile {tile}")
    time.sleep(2)
    try:
        for expected in ("started", "stopped"):
            shell(f"cmd statusbar click-tile {tile}")
            wait_status(expected)
            print("    tile ->", expected)
    finally:
        shell(f"cmd statusbar remove-tile {tile}")
        call("setup")


@test
def revoke(server):
    connect(request("xray", "vpn"))
    call("events")
    shell("am start -n com.android.settings/.Settings; input keyevent KEYCODE_HOME")
    shell(f"appops set {PKG} ACTIVATE_VPN default")
    try:
        call("start", **request("xray", "vpn"))
        raise AssertionError("started without the permission")
    except PlatformError as e:
        print("    without consent:", e.args)
        assert e.code == "permission_denied"
    finally:
        shell(f"appops set {PKG} ACTIVATE_VPN allow")
    disconnect()


def harness_alive():
    """The id of the Flutter engine that answers, or None."""
    try:
        return call("engine_id", _timeout=2)
    except (OSError, http.client.HTTPException):
        return None


def launch():
    shell(f"am start -n {PKG}/.MainActivity", check=True)
    adb("forward", "tcp:9999", "tcp:9999")
    wait(harness_alive, "harness", 40)


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--apk")
    p.add_argument("--xray", required=True)
    p.add_argument("--only", default="")
    a = p.parse_args()
    if a.apk:
        adb("install", "-r", a.apk, timeout=180)
    shell(f"appops set {PKG} ACTIVATE_VPN allow", check=True)
    shell(f"pm grant {PKG} android.permission.POST_NOTIFICATIONS")
    server = Server(a.xray)
    failed = []
    try:
        launch()
        for name in a.only.split(",") if a.only else TESTS:
            print(f"== {name}")
            try:
                TESTS[name](server)
                print("   PASS")
            except Exception as e:  # keep going, so that one run shows everything
                failed.append(name)
                line = next(f.lineno for f in reversed(traceback.extract_tb(e.__traceback__)) if f.filename == __file__)
                print(f"   FAIL line {line} {type(e).__name__}: {e}")
                try:
                    call("stop")
                except Exception:
                    launch()
                time.sleep(2)
    finally:
        server.process.terminate()
    print("FAILED: " + ", ".join(failed) if failed else "ALL PASSED")
    sys.exit(bool(failed))


if __name__ == "__main__":
    main()
