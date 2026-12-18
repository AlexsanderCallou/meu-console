#!/usr/bin/env bats
load helpers
setup() { setup_isolated; }

@test "setup-power-performance.py encodes protobuf settings and installs screensaver idempotently" {
  python3 - "$REPO/tools/setup-power-performance.py" <<'PY'
import base64
import importlib.util
import sys
from pathlib import Path

spec = importlib.util.spec_from_file_location("spp", sys.argv[1])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)

raw_str = base64.b64decode(mod.encode_proto_setting(16004, "string", "test-id"))
assert b"test-id" in raw_str
raw_bool = base64.b64decode(mod.encode_proto_setting(16006, "bool", False))
assert len(raw_bool) > 0
raw_int = base64.b64decode(mod.encode_proto_setting(24009, "int32", 1200))
assert len(raw_int) > 0

assert mod.install_ambient_screensaver() is True
assert (mod.SCREENSAVER_DIR / "index.html").is_file()
assert mod.install_ambient_screensaver() is False
PY
}

@test "setup-power-performance.py respects XDG_CONFIG_HOME and backs up powerdevilrc only when changed" {
  local stub_bin="$BATS_TEST_TMPDIR/kde-bin"
  local state_file="$BATS_TEST_TMPDIR/kde-state.json"
  local write_log="$BATS_TEST_TMPDIR/kwrite.log"
  mkdir -p "$stub_bin" "$XDG_CONFIG_HOME"
  printf '[AC][Display]\nTurnOffDisplayIdleTimeoutSec=300\n' > "$XDG_CONFIG_HOME/powerdevilrc"

  cat > "$stub_bin/kreadconfig6" <<EOF
#!/usr/bin/env python3
import json, sys
from pathlib import Path
args = sys.argv[1:]
groups, key, i = [], None, 0
while i < len(args):
    if args[i] == "--group":
        groups.append(args[i + 1]); i += 2
    elif args[i] == "--key":
        key = args[i + 1]; i += 2
    else:
        i += 1
state = json.loads(Path("$state_file").read_text()) if Path("$state_file").exists() else {}
val = state.get("/".join(groups) + ":" + (key or ""), "")
if val:
    print(val)
EOF
  cat > "$stub_bin/kwriteconfig6" <<EOF
#!/usr/bin/env python3
import json, sys
from pathlib import Path
args = sys.argv[1:]
groups, key, val, i = [], None, None, 0
while i < len(args):
    if args[i] == "--group":
        groups.append(args[i + 1]); i += 2
    elif args[i] == "--key":
        key, val = args[i + 1], args[i + 2]; i += 3
    else:
        i += 1
p = Path("$state_file")
state = json.loads(p.read_text()) if p.exists() else {}
state["/".join(groups) + ":" + (key or "")] = val
p.write_text(json.dumps(state))
with open("$write_log", "a") as fh:
    fh.write(f"{'/'.join(groups)}:{key}={val}\n")
EOF
  chmod +x "$stub_bin/kreadconfig6" "$stub_bin/kwriteconfig6"

  PATH="$stub_bin:$PATH" python3 - "$REPO/tools/setup-power-performance.py" "$XDG_CONFIG_HOME" "$write_log" <<'PY'
import importlib.util
import sys
from pathlib import Path

spec = importlib.util.spec_from_file_location("spp", sys.argv[1])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)

cfg_dir = Path(sys.argv[2])
write_log = Path(sys.argv[3])
assert mod.POWERDEVILRC == cfg_dir / "powerdevilrc", f"got {mod.POWERDEVILRC}"
assert mod.configure_kde_powerdevil() is True
backups_first = list(cfg_dir.glob("powerdevilrc.bak-*"))
assert len(backups_first) == 1
writes_first = len(write_log.read_text().splitlines())
assert writes_first == 7

assert mod.configure_kde_powerdevil() is False
backups_second = list(cfg_dir.glob("powerdevilrc.bak-*"))
assert len(backups_second) == 1, f"unexpected backup on no-op rerun: {backups_second}"
assert len(write_log.read_text().splitlines()) == writes_first
PY
}

@test "setup-power-performance.py handles missing CEF debugger URL or closed websocket without crashing" {
  python3 - "$REPO/tools/setup-power-performance.py" <<'PY'
import importlib.util
import io
import json
import signal
import socket
import sys
import threading

signal.alarm(3)

spec = importlib.util.spec_from_file_location("spp", sys.argv[1])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)

# Case 1: SharedJSContext missing webSocketDebuggerUrl
mod.urllib.request.urlopen = lambda *a, **kw: io.BytesIO(
    json.dumps([{"title": "SharedJSContext"}]).encode()
)
res = mod.configure_steam_gamemode()
assert res["applied"] is False

# Case 2: WebSocket server closes immediately on connect (EOF during handshake)
srv = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
srv.bind(("127.0.0.1", 0))
srv.listen(1)
port = srv.getsockname()[1]

def accept_and_close():
    conn, _ = srv.accept()
    conn.close()
    srv.close()

t = threading.Thread(target=accept_and_close, daemon=True)
t.start()

mod.urllib.request.urlopen = lambda *a, **kw: io.BytesIO(
    json.dumps([{"title": "SharedJSContext", "webSocketDebuggerUrl": f"ws://127.0.0.1:{port}/devtools/page/1"}]).encode()
)
res2 = mod.configure_steam_gamemode()
assert res2["applied"] is False
t.join(timeout=2)
PY
}

@test "setup-power-performance.py configures BlueZ and USB BT autosuspend idempotently with backup" {
  python3 - "$REPO/tools/setup-power-performance.py" "$BATS_TEST_TMPDIR/etc" <<'PY'
import configparser
import importlib.util
import sys
from pathlib import Path

spec = importlib.util.spec_from_file_location("spp", sys.argv[1])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)

etc = Path(sys.argv[2])
bt_conf = etc / "bluetooth/main.conf"
bt_conf.parent.mkdir(parents=True)
original_bt_conf = (
    "[General]\nAlwaysPairable=true\nPrivacy=device\nPrivacy=network\n"
    "[Policy]\nAutoEnable=false\n"
    "[LE]\nConnectionLatency=0\n"
)
bt_conf.write_text(original_bt_conf, encoding="utf-8")

modprobe_conf = etc / "modprobe.d/99-meu-console-bt.conf"
modprobe_conf.parent.mkdir(parents=True)
modprobe_conf.write_text("options btusb enable_autosuspend=y\n", encoding="utf-8")

# First run: merges and deduplicates BlueZ settings, creates backups, writes modprobe + udev rules
res1 = mod.configure_bluetooth_always_on(etc_root=etc, reload_services=False)
assert res1["bluez_updated"] is True
assert res1["modprobe_updated"] is True
assert res1["udev_updated"] is True

bt_backups = list(bt_conf.parent.glob("main.conf.bak-*"))
assert len(bt_backups) == 1
bak_text = bt_backups[0].read_text(encoding="utf-8")
assert "Privacy=device" in bak_text
assert "AutoEnable=false" in bak_text

modprobe_backups = list(modprobe_conf.parent.glob("99-meu-console-bt.conf.bak-*"))
assert len(modprobe_backups) == 1
assert "enable_autosuspend=y" in modprobe_backups[0].read_text(encoding="utf-8")

merged_text = bt_conf.read_text(encoding="utf-8")
assert sum(1 for line in merged_text.splitlines() if line.startswith("Privacy=")) == 1

cp = configparser.ConfigParser(interpolation=None)
cp.optionxform = str
cp.read(bt_conf, encoding="utf-8")
assert cp.get("General", "AlwaysPairable") == "true"
assert cp.get("General", "Privacy") == "off"
assert cp.get("General", "FastConnectable") == "true"
assert cp.get("Policy", "AutoEnable") == "true"
assert cp.get("Policy", "ReconnectAttempts") == "7"
assert cp.get("Policy", "ReconnectIntervals") == "1,2,4,8,16,32,64"
assert cp.get("LE", "ConnectionLatency") == "0"

assert modprobe_conf.read_text(encoding="utf-8") == "options btusb enable_autosuspend=n\n"
udev_rule = etc / "udev/rules.d/99-meu-console-bt-nosuspend.rules"
assert (
    udev_rule.read_text(encoding="utf-8")
    == 'ACTION=="add", SUBSYSTEM=="usb", ATTR{bDeviceClass}=="e0", TEST=="power/control", ATTR{power/control}="on"\n'
)

# Second run: strictly idempotent, zero extra backups
res2 = mod.configure_bluetooth_always_on(etc_root=etc, reload_services=False)
assert res2["bluez_updated"] is False
assert res2["modprobe_updated"] is False
assert res2["udev_updated"] is False
assert len(list(bt_conf.parent.glob("main.conf.bak-*"))) == 1
assert len(list(modprobe_conf.parent.glob("99-meu-console-bt.conf.bak-*"))) == 1
PY
}

@test "setup-power-performance.py --bluetooth refuses non-root execution without mutating host" {
  python3 - "$REPO/tools/setup-power-performance.py" <<'PY'
import contextlib
import importlib.util
import io
import sys

spec = importlib.util.spec_from_file_location("spp", sys.argv[1])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)

mod.os.geteuid = lambda: 1000
def _fail_if_called(*args, **kwargs):
    raise AssertionError("configure_bluetooth_always_on must not be called as non-root")
mod.configure_bluetooth_always_on = _fail_if_called

err_buf = io.StringIO()
with contextlib.redirect_stderr(err_buf):
    rc = mod.main(["--bluetooth"])

assert rc == 1, f"expected rc=1, got {rc}"
err = err_buf.getvalue().lower()
assert "sudo" in err or "root" in err, f"unexpected stderr: {err!r}"
PY
}
