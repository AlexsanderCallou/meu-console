#!/usr/bin/env python3
"""Configure full-performance, no-suspend, 20m ambient wallpaper, 2h display-off, and Bluetooth reconnect watchdog for meu-console."""
import argparse
import base64
from datetime import datetime
import json
import os
from pathlib import Path
import re
import shutil
import socket
import struct
import subprocess
import sys
import tempfile
import urllib.request

HOME = Path.home()
XDG_CONFIG_HOME = Path(os.environ.get("XDG_CONFIG_HOME") or (HOME / ".config"))
STEAM_DIR = HOME / ".local/share/Steam"
SCREENSAVER_NAME = "meu-console-ambient"
SCREENSAVER_DIR = STEAM_DIR / "config/uioverrides/screensavers" / SCREENSAVER_NAME
SCREENSAVER_ID = f"uioverride-{SCREENSAVER_NAME}"
POWERDEVILRC = XDG_CONFIG_HOME / "powerdevilrc"
BT_WATCHDOG_SRC = Path(__file__).resolve().with_name("bt-watchdog.py")
BT_WATCHDOG_BIN = HOME / ".local/bin/meu-console-bt-watchdog.py"
BT_WATCHDOG_UNIT_NAME = "meu-console-bt-watchdog.service"
BT_WATCHDOG_UNIT = XDG_CONFIG_HOME / "systemd/user" / BT_WATCHDOG_UNIT_NAME

BT_WATCHDOG_SERVICE_CONTENT = """[Unit]
Description=meu-console Bluetooth Gamepad Reconnect Watchdog
After=graphical-session.target

[Service]
Type=simple
ExecStart=/usr/bin/python3 %h/.local/bin/meu-console-bt-watchdog.py
Restart=on-failure
RestartSec=3

[Install]
WantedBy=default.target
"""

# Steam ClientSettings protobuf field numbers (verified on Steam build 1797451042)
STEAM_SETTINGS_SPEC = (
    ("screensaver_current_id", 16004, "string", SCREENSAVER_ID),
    ("screensaver_while_ingame", 16006, "bool", False),
    ("steamos_wifi_power_management_enabled", 220018, "bool", False),
    ("system_idle_suspend_battery_sec", 24003, "int32", 0),
    ("system_idle_suspend_ac_sec", 24004, "int32", 0),
    ("system_enable_low_power_downloads", 24005, "bool", False),
    ("system_idle_screensaver_battery_sec", 24008, "int32", 1200),
    ("system_idle_screensaver_ac_sec", 24009, "int32", 1200),
)

AMBIENT_HTML = """<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <title>meu-console Ambient</title>
  <style>
    * { box-sizing: border-box; margin: 0; padding: 0; }
    html, body {
      width: 100%;
      height: 100%;
      overflow: hidden;
      background: #000000;
      font-family: "Inter", "Noto Sans", system-ui, -apple-system, sans-serif;
      color: rgba(255, 255, 255, 0.92);
    }
    #stage {
      position: fixed;
      inset: 0;
      transition: opacity 4s ease;
      background: #05070d;
    }
    #stage.blackout {
      opacity: 0;
    }
    .layer {
      position: absolute;
      inset: -12%;
      background-size: cover;
      background-position: center;
      opacity: 0;
      transition: opacity 6s ease-in-out;
      animation: drift 42s ease-in-out infinite alternate;
      will-change: transform, opacity;
    }
    .layer.active {
      opacity: 1;
    }
    .p0 {
      background:
        radial-gradient(circle at 22% 30%, rgba(56, 130, 246, 0.52), transparent 52%),
        radial-gradient(circle at 78% 70%, rgba(139, 92, 246, 0.45), transparent 54%),
        radial-gradient(circle at 50% 50%, rgba(15, 23, 42, 0.92), #030712 85%);
    }
    .p1 {
      background:
        radial-gradient(circle at 72% 28%, rgba(16, 185, 129, 0.44), transparent 50%),
        radial-gradient(circle at 26% 74%, rgba(14, 165, 233, 0.46), transparent 54%),
        radial-gradient(circle at 50% 50%, rgba(12, 24, 38, 0.92), #020617 85%);
    }
    .p2 {
      background:
        radial-gradient(circle at 30% 65%, rgba(244, 63, 94, 0.38), transparent 52%),
        radial-gradient(circle at 74% 32%, rgba(245, 158, 11, 0.34), transparent 50%),
        radial-gradient(circle at 50% 50%, rgba(24, 16, 32, 0.92), #07050c 85%);
    }
    .p3 {
      background:
        radial-gradient(circle at 65% 60%, rgba(99, 102, 241, 0.48), transparent 52%),
        radial-gradient(circle at 28% 28%, rgba(6, 182, 212, 0.40), transparent 50%),
        radial-gradient(circle at 50% 50%, rgba(15, 23, 42, 0.94), #030712 85%);
    }
    .vignette {
      position: absolute;
      inset: 0;
      background: radial-gradient(circle at center, transparent 35%, rgba(0, 0, 0, 0.68) 100%);
      pointer-events: none;
    }
    #clock-wrap {
      position: absolute;
      transition: left 3s ease, top 3s ease, opacity 2s ease;
      text-shadow: 0 4px 28px rgba(0, 0, 0, 0.72);
      user-select: none;
    }
    #time {
      font-size: clamp(3.6rem, 7vw, 6.2rem);
      font-weight: 300;
      letter-spacing: 0.04em;
      line-height: 1;
    }
    #date {
      margin-top: 0.5rem;
      font-size: clamp(1rem, 1.8vw, 1.5rem);
      font-weight: 400;
      letter-spacing: 0.06em;
      color: rgba(255, 255, 255, 0.72);
      text-transform: capitalize;
    }
    @keyframes drift {
      0%   { transform: scale(1.04) translate(-1.5%, -1.0%); }
      50%  { transform: scale(1.10) translate(1.5%, 1.2%); }
      100% { transform: scale(1.05) translate(-0.8%, 1.6%); }
    }
  </style>
</head>
<body>
  <div id="stage">
    <div class="layer p0 active"></div>
    <div class="layer p1"></div>
    <div class="layer p2"></div>
    <div class="layer p3"></div>
    <div class="vignette"></div>
    <div id="clock-wrap">
      <div id="time">00:00</div>
      <div id="date"></div>
    </div>
  </div>
  <script>
    // Fade to pure black 100 minutes after screensaver starts (20m + 100m = 2h total idle)
    const BLACKOUT_AFTER_MS = 100 * 60 * 1000;
    const layers = Array.from(document.querySelectorAll(".layer"));
    const clockWrap = document.getElementById("clock-wrap");
    const timeEl = document.getElementById("time");
    const dateEl = document.getElementById("date");
    const stage = document.getElementById("stage");

    const positions = [
      { left: "8%",  top: "70%" },
      { left: "64%", top: "68%" },
      { left: "10%", top: "14%" },
      { left: "62%", top: "14%" },
      { left: "36%", top: "40%" },
    ];
    let paletteIdx = 0;
    let posIdx = 0;

    function updateClock() {
      const now = new Date();
      timeEl.textContent = now.toLocaleTimeString([], { hour: "2-digit", minute: "2-digit", hour12: false });
      dateEl.textContent = now.toLocaleDateString([], { weekday: "long", day: "numeric", month: "long" });
    }

    function moveClock() {
      const p = positions[posIdx % positions.length];
      clockWrap.style.left = p.left;
      clockWrap.style.top = p.top;
      posIdx++;
    }

    function rotatePalette() {
      layers[paletteIdx].classList.remove("active");
      paletteIdx = (paletteIdx + 1) % layers.length;
      layers[paletteIdx].classList.add("active");
    }

    updateClock();
    moveClock();
    setInterval(updateClock, 10000);
    setInterval(moveClock, 60000);
    setInterval(rotatePalette, 25000);
    setTimeout(() => stage.classList.add("blackout"), BLACKOUT_AFTER_MS);
  </script>
</body>
</html>
"""


def encode_varint(value: int) -> bytes:
    out = bytearray()
    v = value & 0xFFFFFFFFFFFFFFFF
    while True:
        byte = v & 0x7F
        v >>= 7
        if v:
            out.append(byte | 0x80)
        else:
            out.append(byte)
            break
    return bytes(out)


def encode_proto_setting(field_num: int, kind: str, value) -> str:
    if kind in ("int32", "bool"):
        tag = encode_varint((field_num << 3) | 0)
        payload = encode_varint(int(bool(value)) if kind == "bool" else int(value))
        raw = tag + payload
    elif kind == "string":
        tag = encode_varint((field_num << 3) | 2)
        b = str(value).encode("utf-8")
        raw = tag + encode_varint(len(b)) + b
    else:
        raise ValueError(f"Unsupported kind: {kind}")
    return base64.b64encode(raw).decode("ascii")


def _backup_file(path: Path) -> None:
    stamp = datetime.now().strftime("%Y%m%d-%H%M%S")
    bak = path.with_name(f"{path.name}.bak-{stamp}")
    if bak.exists():
        bak = path.with_name(f"{path.name}.bak-{stamp}-{os.getpid()}")
    shutil.copy2(path, bak)


def atomic_write(path: Path, content: str, mode: int = 0o644, backup: bool = False) -> bool:
    path.parent.mkdir(parents=True, exist_ok=True)
    if path.exists():
        if path.read_text(encoding="utf-8", errors="replace") == content:
            return False
        if backup:
            _backup_file(path)
    tmp_path: Path | None = None
    try:
        with tempfile.NamedTemporaryFile(dir=path.parent, delete=False, mode="w", encoding="utf-8") as tmp:
            tmp.write(content)
            tmp_path = Path(tmp.name)
        tmp_path.chmod(mode)
        os.replace(tmp_path, path)
    except Exception:
        if tmp_path is not None:
            tmp_path.unlink(missing_ok=True)
        raise
    return True


def install_ambient_screensaver() -> bool:
    return atomic_write(SCREENSAVER_DIR / "index.html", AMBIENT_HTML, mode=0o644)


def _read_kde_key(groups: tuple[str, ...], key: str) -> str | None:
    if not shutil.which("kreadconfig6"):
        return None
    cmd = ["kreadconfig6", "--file", str(POWERDEVILRC)]
    for g in groups:
        cmd.extend(["--group", g])
    cmd.extend(["--key", key])
    res = subprocess.run(cmd, capture_output=True, text=True)
    if res.returncode != 0:
        return None
    return res.stdout.strip()


def configure_kde_powerdevil() -> bool:
    if not shutil.which("kwriteconfig6"):
        print("kwriteconfig6 not available; skipping KDE powerdevilrc.", flush=True)
        return False
    writes = [
        (("AC", "SuspendAndShutdown"), "AutoSuspendAction", "0"),
        (("AC", "Display"), "DimDisplayWhenIdle", "false"),
        (("AC", "Display"), "LockBeforeTurnOffDisplay", "false"),
        (("AC", "Display"), "TurnOffDisplayWhenIdle", "true"),
        (("AC", "Display"), "TurnOffDisplayIdleTimeoutSec", "7200"),
        (("AC", "Display"), "TurnOffDisplayIdleTimeoutWhenLockedSec", "7200"),
        (("AC", "Performance"), "PowerProfile", "performance"),
    ]
    pending_writes = []
    for groups, key, val in writes:
        current = _read_kde_key(groups, key)
        if current != val:
            pending_writes.append((groups, key, val))
    if not pending_writes:
        return False
    if POWERDEVILRC.is_file():
        _backup_file(POWERDEVILRC)
    for groups, key, val in pending_writes:
        cmd = ["kwriteconfig6", "--file", str(POWERDEVILRC)]
        for g in groups:
            cmd.extend(["--group", g])
        cmd.extend(["--key", key, val])
        subprocess.run(cmd, check=True)
    return True


def ws_eval(ws_url: str, expr: str):
    _, rest = ws_url.split("://", 1)
    hostport, path = rest.split("/", 1)
    host, port = hostport.split(":")
    with socket.create_connection((host, int(port)), timeout=5) as s:
        key = base64.b64encode(b"0123456789abcdef").decode()
        s.sendall(
            f"GET /{path} HTTP/1.1\r\nHost: {hostport}\r\nUpgrade: websocket\r\n"
            f"Connection: Upgrade\r\nSec-WebSocket-Key: {key}\r\nSec-WebSocket-Version: 13\r\n\r\n".encode()
        )
        buf = b""
        while b"\r\n\r\n" not in buf:
            chunk = s.recv(4096)
            if not chunk:
                raise ConnectionError("WebSocket closed during HTTP handshake")
            buf += chunk
        header_raw, leftover = buf.split(b"\r\n\r\n", 1)
        status_line = header_raw.split(b"\r\n", 1)[0]
        if b" 101 " not in status_line:
            raise ConnectionError(f"Unexpected WebSocket handshake status: {status_line!r}")

        rx_buf = bytearray(leftover)

        def send_frame(msg: str):
            payload = msg.encode("utf-8")
            mask = b"\x12\x34\x56\x78"
            header = bytearray([0x81])
            n = len(payload)
            if n < 126:
                header.append(0x80 | n)
            elif n < 65536:
                header.append(0x80 | 126)
                header.extend(struct.pack("!H", n))
            else:
                header.append(0x80 | 127)
                header.extend(struct.pack("!Q", n))
            header.extend(mask)
            s.sendall(bytes(header) + bytes(b ^ mask[i % 4] for i, b in enumerate(payload)))

        def recvn(k: int) -> bytes:
            while len(rx_buf) < k:
                c = s.recv(max(4096, k - len(rx_buf)))
                if not c:
                    raise ConnectionError("WebSocket closed unexpectedly")
                rx_buf.extend(c)
            out = bytes(rx_buf[:k])
            del rx_buf[:k]
            return out

        def recv_frame() -> tuple[int, bytes]:
            h = recvn(2)
            opcode = h[0] & 0x0F
            n = h[1] & 0x7F
            if n == 126:
                n = struct.unpack("!H", recvn(2))[0]
            elif n == 127:
                n = struct.unpack("!Q", recvn(8))[0]
            return opcode, recvn(n)

        send_frame(
            json.dumps(
                {
                    "id": 1,
                    "method": "Runtime.evaluate",
                    "params": {"expression": expr, "awaitPromise": True, "returnByValue": True},
                }
            )
        )
        for _ in range(15):
            opcode, payload = recv_frame()
            if opcode == 0x8:
                return None
            if opcode != 0x1:
                continue
            r = json.loads(payload.decode("utf-8", "replace"))
            if r.get("id") == 1:
                return r.get("result", {}).get("result", {}).get("value")
    return None


def configure_steam_gamemode() -> dict:
    try:
        targets = json.loads(urllib.request.urlopen("http://127.0.0.1:8080/json", timeout=4).read())
    except Exception as err:
        return {"applied": False, "reason": f"Steam CEF 8080 unavailable: {err}"}

    shared = next((t for t in targets if t.get("title") == "SharedJSContext"), None)
    if not shared:
        return {"applied": False, "reason": "SharedJSContext not found"}

    ws_url = shared.get("webSocketDebuggerUrl")
    if not ws_url:
        return {"applied": False, "reason": "SharedJSContext has no webSocketDebuggerUrl"}

    encoded_calls = [
        (name, encode_proto_setting(field_num, kind, val))
        for name, field_num, kind, val in STEAM_SETTINGS_SPEC
    ]
    js = f"""(async () => {{
        const calls = {json.dumps(encoded_calls)};
        for (const [name, b64] of calls) {{
            window.SteamClient.Settings.SetSetting(b64);
        }}
        await new Promise(r => setTimeout(r, 400));
        const st = window.settingsStore?.m_ClientSettings || {{}};
        const keys = calls.map(c => c[0]);
        const verified = {{}};
        for (const k of keys) verified[k] = st[k];
        return JSON.stringify({{applied: true, verified}});
    }})()"""
    try:
        raw = ws_eval(ws_url, js)
    except Exception as err:
        return {"applied": False, "reason": f"Steam CEF evaluation failed: {err}"}
    return json.loads(raw) if raw else {"applied": False, "reason": "empty CEF response"}


def _merge_bluez_conf(existing: str, desired: dict[str, dict[str, str]]) -> str:
    sections: dict[str, list[str]] = {}
    order: list[str] = []
    cur = ""
    for line in (existing.splitlines() if existing else []):
        s = line.strip()
        if s.startswith("[") and s.endswith("]"):
            cur = s[1:-1]
            if cur not in sections:
                sections[cur] = []
                order.append(cur)
        else:
            if cur not in sections:
                sections[cur] = []
                order.append(cur)
            sections[cur].append(line)

    for sec, kv in desired.items():
        if sec not in sections:
            sections[sec] = []
            order.append(sec)
        seen: set[str] = set()
        new_lines: list[str] = []
        for line in sections[sec]:
            m = re.match(r"^\s*([A-Za-z0-9_]+)\s*=", line)
            if m and m.group(1) in kv:
                k = m.group(1)
                if k in seen:
                    continue
                new_lines.append(f"{k}={kv[k]}")
                seen.add(k)
            else:
                new_lines.append(line)
        for k, v in kv.items():
            if k not in seen:
                new_lines.append(f"{k}={v}")
        sections[sec] = new_lines

    out: list[str] = []
    for sec in order:
        if sec:
            out.append(f"[{sec}]")
        out.extend(sections[sec])
    return "\n".join(out).rstrip() + "\n"


def configure_bluetooth_always_on(
    etc_root: Path | None = None,
    reload_services: bool = True,
) -> dict:
    etc = etc_root or Path("/etc")
    bt_conf = etc / "bluetooth/main.conf"
    existing = bt_conf.read_text(encoding="utf-8", errors="replace") if bt_conf.is_file() else ""
    desired = {
        "General": {
            "Privacy": "off",
            "FastConnectable": "true",
        },
        "Policy": {
            "AutoEnable": "true",
            "ReconnectAttempts": "7",
            "ReconnectIntervals": "1,2,4,8,16,32,64",
        },
    }
    bluez_updated = atomic_write(bt_conf, _merge_bluez_conf(existing, desired), mode=0o644, backup=True)
    modprobe_updated = atomic_write(
        etc / "modprobe.d/99-meu-console-bt.conf",
        "options btusb enable_autosuspend=n\n",
        mode=0o644,
        backup=True,
    )
    udev_updated = atomic_write(
        etc / "udev/rules.d/99-meu-console-bt-nosuspend.rules",
        'ACTION=="add", SUBSYSTEM=="usb", ATTR{bDeviceClass}=="e0", TEST=="power/control", ATTR{power/control}="on"\n',
        mode=0o644,
        backup=True,
    )

    usb_woken: list[str] = []
    if reload_services:
        usb_root = Path("/sys/bus/usb/devices")
        if usb_root.is_dir():
            for dev in sorted(usb_root.iterdir()):
                cls = dev / "bDeviceClass"
                ctrl = dev / "power/control"
                try:
                    if cls.is_file() and cls.read_text(encoding="utf-8").strip() == "e0" and ctrl.is_file():
                        if ctrl.read_text(encoding="utf-8").strip() != "on":
                            ctrl.write_text("on\n", encoding="utf-8")
                            usb_woken.append(dev.name)
                except OSError:
                    continue
        if udev_updated and shutil.which("udevadm"):
            subprocess.run(["udevadm", "control", "--reload-rules"], check=False)
        if bluez_updated and shutil.which("systemctl"):
            subprocess.run(["systemctl", "restart", "bluetooth"], check=False)

    return {
        "bluez_updated": bluez_updated,
        "modprobe_updated": modprobe_updated,
        "udev_updated": udev_updated,
        "usb_bt_woken": usb_woken,
    }


def install_bluetooth_watchdog(enable_service: bool = True) -> dict:
    if not BT_WATCHDOG_SRC.is_file():
        return {"script_updated": False, "unit_updated": False, "service_enabled": False, "reason": "bt-watchdog.py missing"}

    script_updated = atomic_write(
        BT_WATCHDOG_BIN,
        BT_WATCHDOG_SRC.read_text(encoding="utf-8"),
        mode=0o755,
        backup=True,
    )
    unit_updated = atomic_write(
        BT_WATCHDOG_UNIT,
        BT_WATCHDOG_SERVICE_CONTENT,
        mode=0o644,
        backup=True,
    )

    service_enabled = False
    service_active = False
    reason = ""
    if enable_service and shutil.which("systemctl"):
        env_check = subprocess.run(["systemctl", "--user", "show-environment"], capture_output=True, text=True)
        if env_check.returncode == 0:
            subprocess.run(["systemctl", "--user", "daemon-reload"], capture_output=True, text=True, check=False)
            enable_res = subprocess.run(
                ["systemctl", "--user", "enable", BT_WATCHDOG_UNIT_NAME],
                capture_output=True,
                text=True,
            )
            service_enabled = enable_res.returncode == 0
            if service_enabled:
                action = "restart" if (script_updated or unit_updated) else "start"
                act_res = subprocess.run(
                    ["systemctl", "--user", action, BT_WATCHDOG_UNIT_NAME],
                    capture_output=True,
                    text=True,
                )
                service_active = act_res.returncode == 0
                if not service_active:
                    reason = (act_res.stderr or act_res.stdout).strip()
            else:
                reason = (enable_res.stderr or enable_res.stdout).strip()
        else:
            reason = "systemd user session unavailable"

    result = {
        "script_updated": script_updated,
        "unit_updated": unit_updated,
        "service_enabled": service_enabled,
        "service_active": service_active,
        "script_path": str(BT_WATCHDOG_BIN),
        "unit_path": str(BT_WATCHDOG_UNIT),
    }
    if reason:
        result["reason"] = reason
    return result


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    p = argparse.ArgumentParser(
        description=(
            "Configure full-performance power settings, ambient screensaver, "
            "user-session Bluetooth reconnect watchdog service, and optional /etc Bluetooth keepalive."
        )
    )
    p.add_argument(
        "--bluetooth",
        action="store_true",
        help="Configure only system-wide /etc Bluetooth keepalive settings (disable USB autosuspend and BLE address rotation; requires sudo/root).",
    )
    return p.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    if args.bluetooth:
        if os.geteuid() != 0:
            print("Error: --bluetooth modifies /etc and requires root (run with sudo).", file=sys.stderr, flush=True)
            return 1
        bt_res = configure_bluetooth_always_on()
        print(json.dumps({"bluetooth_always_on": bt_res}, indent=2), flush=True)
        return 0

    ss_changed = install_ambient_screensaver()
    kde_ok = configure_kde_powerdevil()
    steam_res = configure_steam_gamemode()
    bt_watchdog_res = install_bluetooth_watchdog()

    tuned_active = "unknown"
    if shutil.which("tuned-adm"):
        p = subprocess.run(["tuned-adm", "active"], capture_output=True, text=True)
        tuned_active = p.stdout.strip() or p.stderr.strip()

    print(
        json.dumps(
            {
                "screensaver_installed_or_updated": ss_changed,
                "screensaver_path": str(SCREENSAVER_DIR / "index.html"),
                "kde_powerdevil_configured": kde_ok,
                "steam_gamemode": steam_res,
                "bt_watchdog": bt_watchdog_res,
                "tuned_status": tuned_active,
            },
            indent=2,
        ),
        flush=True,
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
