#!/usr/bin/env python3
"""User-session Bluetooth watchdog for BLE HOGP gamepad reconnection issues.

Works around BlueZ BLE HOGP state stalls (such as `bt_uhid_input: Invalid
argument (22)`) by safely power-cycling the local Bluetooth adapter via
`bluetoothctl` when either:
  1. `bluetoothd` logs a `bt_uhid_input`/`bt_uhid_send: Invalid argument` burst, or
  2. A Bluetooth device disconnects and zero Bluetooth devices remain connected.

Safety guarantees:
  - Never turns Bluetooth on if the adapter is currently `Powered: no`.
  - Fails closed if `bluetoothctl devices Connected` fails (never interrupts
    active Bluetooth audio or secondary controllers on error).
  - Retries `bluetoothctl power on` on transient failures and drains any
    in-flight power cycle before exiting on SIGTERM/SIGINT.
  - Enforces a 30-second cooldown between resets to prevent loops.
  - Ignores historical journal entries on startup (`journalctl -n 0`).
"""
from __future__ import annotations

import shutil
import signal
import subprocess
import sys
import threading
import time
from typing import Callable

COOLDOWN_SECONDS = 30.0
UHID_DEBOUNCE_SECONDS = 2.5
DISCONNECT_SETTLE_SECONDS = 4.0
POWER_CYCLE_SLEEP_SECONDS = 2.0
POWER_ON_RETRIES = 3
POWER_ON_RETRY_SLEEP_SECONDS = 1.0

Runner = Callable[[list[str]], tuple[int, str]]


def default_runner(cmd: list[str]) -> tuple[int, str]:
    try:
        res = subprocess.run(cmd, capture_output=True, text=True, timeout=10)
        return res.returncode, res.stdout
    except (OSError, subprocess.SubprocessError) as err:
        return 1, str(err)


def is_uhid_error_line(line: str) -> bool:
    return (
        "bt_uhid_input: Invalid argument" in line
        or "bt_uhid_send: Invalid argument" in line
    )


def parse_dbus_disconnect_line(line: str, state: dict) -> bool:
    stripped = line.strip()
    if stripped.startswith("signal ") or "member=PropertiesChanged" in stripped:
        state["in_device1"] = False
        state["in_connected"] = False
        return False
    if stripped == 'string "org.bluez.Device1"':
        state["in_device1"] = True
        state["in_connected"] = False
        return False
    if not state.get("in_device1"):
        return False
    if stripped == 'string "Connected"':
        state["in_connected"] = True
        return False
    if state.get("in_connected"):
        if "boolean false" in stripped:
            state["in_connected"] = False
            return True
        if "boolean true" in stripped or stripped.startswith("string "):
            state["in_connected"] = False
    return False


class BluetoothWatchdog:
    def __init__(
        self,
        runner: Runner = default_runner,
        clock: Callable[[], float] = time.monotonic,
        sleep: Callable[[float], None] = time.sleep,
        stop_event: threading.Event | None = None,
        cooldown_seconds: float = COOLDOWN_SECONDS,
        uhid_debounce_seconds: float = UHID_DEBOUNCE_SECONDS,
        disconnect_settle_seconds: float = DISCONNECT_SETTLE_SECONDS,
        power_cycle_sleep: float = POWER_CYCLE_SLEEP_SECONDS,
        power_on_retries: int = POWER_ON_RETRIES,
        power_on_retry_sleep: float = POWER_ON_RETRY_SLEEP_SECONDS,
    ) -> None:
        self.runner = runner
        self.clock = clock
        self.sleep = sleep
        self.stop_event = stop_event if stop_event is not None else threading.Event()
        self.cooldown_seconds = cooldown_seconds
        self.uhid_debounce_seconds = uhid_debounce_seconds
        self.disconnect_settle_seconds = disconnect_settle_seconds
        self.power_cycle_sleep = power_cycle_sleep
        self.power_on_retries = max(1, power_on_retries)
        self.power_on_retry_sleep = power_on_retry_sleep
        self._lock = threading.Lock()
        self._timer_lock = threading.Lock()
        self._timers: dict[str, threading.Timer] = {}
        self.last_reset_at: float | None = None

    def is_adapter_powered(self) -> bool:
        rc, out = self.runner(["bluetoothctl", "show"])
        if rc != 0:
            return False
        return any(line.strip() == "Powered: yes" for line in out.splitlines())

    def connected_devices(self) -> list[str] | None:
        rc, out = self.runner(["bluetoothctl", "devices", "Connected"])
        if rc != 0:
            return None
        return [line.strip() for line in out.splitlines() if line.strip().startswith("Device ")]

    def _power_on_with_retries(self) -> bool:
        last_out = ""
        for attempt in range(self.power_on_retries):
            rc, out = self.runner(["bluetoothctl", "power", "on"])
            if rc == 0:
                return True
            last_out = out
            if attempt + 1 < self.power_on_retries:
                self.sleep(self.power_on_retry_sleep)
        print(
            f"[bt-watchdog] error: failed to power Bluetooth back on after {self.power_on_retries} attempts: {last_out.strip()}",
            file=sys.stderr,
            flush=True,
        )
        return False

    def maybe_reset(self, reason: str, require_zero_connected: bool) -> bool:
        with self._lock:
            if self.stop_event.is_set():
                return False
            now = self.clock()
            if self.last_reset_at is not None and (now - self.last_reset_at) < self.cooldown_seconds:
                return False
            if not self.is_adapter_powered():
                return False
            if require_zero_connected:
                devices = self.connected_devices()
                if devices is None or devices:
                    return False

            print(f"[bt-watchdog] cycling Bluetooth adapter (reason={reason})", flush=True)
            try:
                self.runner(["bluetoothctl", "power", "off"])
                self.sleep(self.power_cycle_sleep)
            finally:
                self._power_on_with_retries()
                self.last_reset_at = self.clock()
            return True

    def schedule_reset(self, key: str, delay: float, reason: str, require_zero_connected: bool) -> bool:
        with self._timer_lock:
            if self.stop_event.is_set():
                return False
            existing = self._timers.get(key)
            if existing is not None and existing.is_alive():
                if key == "uhid":
                    return False
                existing.cancel()

            def _fire() -> None:
                self.maybe_reset(reason=reason, require_zero_connected=require_zero_connected)

            timer = threading.Timer(delay, _fire)
            timer.daemon = True
            self._timers[key] = timer
            timer.start()
            return True

    def cancel_timers(self) -> None:
        with self._timer_lock:
            for timer in self._timers.values():
                timer.cancel()
            self._timers.clear()

    def drain_and_cancel(self) -> None:
        self.stop_event.set()
        self.cancel_timers()
        # Wait for any in-flight power cycle to finish powering the adapter back on.
        with self._lock:
            pass


def _stream_process(
    cmd: list[str],
    stop_event: threading.Event,
    procs: list[subprocess.Popen],
    procs_lock: threading.Lock,
    on_line: Callable[[str], None],
    on_start: Callable[[], None] | None = None,
) -> None:
    while not stop_event.is_set():
        if on_start is not None:
            on_start()
        try:
            proc = subprocess.Popen(
                cmd,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                text=True,
                bufsize=1,
            )
        except OSError as err:
            print(f"[bt-watchdog] failed to start {cmd[0]}: {err}", file=sys.stderr, flush=True)
            stop_event.wait(5.0)
            continue

        with procs_lock:
            procs.append(proc)
            if stop_event.is_set():
                proc.terminate()
        try:
            if proc.stdout is not None:
                for line in proc.stdout:
                    if stop_event.is_set():
                        break
                    on_line(line)
        finally:
            with procs_lock:
                if proc in procs:
                    procs.remove(proc)
            if proc.poll() is None:
                proc.terminate()
                try:
                    proc.wait(timeout=3)
                except subprocess.TimeoutExpired:
                    proc.kill()
                    proc.wait()
            if not stop_event.is_set() and proc.returncode not in (0, None):
                err_msg = ""
                if proc.stderr is not None:
                    err_msg = proc.stderr.read().strip()
                if err_msg:
                    print(f"[bt-watchdog] {cmd[0]} exited ({proc.returncode}): {err_msg}", file=sys.stderr, flush=True)
        if not stop_event.is_set():
            stop_event.wait(5.0)


def run_forever() -> int:
    if not shutil.which("bluetoothctl"):
        print("[bt-watchdog] bluetoothctl not found; exiting.", file=sys.stderr, flush=True)
        return 1

    stop_event = threading.Event()
    watchdog = BluetoothWatchdog(stop_event=stop_event)
    procs: list[subprocess.Popen] = []
    procs_lock = threading.Lock()

    def _shutdown(_signum: int, _frame: object) -> None:
        # Signal handler must stay lock-free; main thread performs all cleanup.
        stop_event.set()

    signal.signal(signal.SIGTERM, _shutdown)
    signal.signal(signal.SIGINT, _shutdown)

    threads: list[threading.Thread] = []

    if shutil.which("journalctl"):
        def _on_journal_line(line: str) -> None:
            if is_uhid_error_line(line):
                watchdog.schedule_reset(
                    key="uhid",
                    delay=watchdog.uhid_debounce_seconds,
                    reason="uhid_einval",
                    require_zero_connected=False,
                )

        t_journal = threading.Thread(
            target=_stream_process,
            args=(
                ["journalctl", "-u", "bluetooth", "-f", "-n", "0", "-o", "cat"],
                stop_event,
                procs,
                procs_lock,
                _on_journal_line,
            ),
            daemon=True,
        )
        t_journal.start()
        threads.append(t_journal)

    if shutil.which("dbus-monitor"):
        dbus_state: dict = {}

        def _on_dbus_line(line: str) -> None:
            if parse_dbus_disconnect_line(line, dbus_state):
                watchdog.schedule_reset(
                    key="disconnect",
                    delay=watchdog.disconnect_settle_seconds,
                    reason="idle_disconnect",
                    require_zero_connected=True,
                )

        t_dbus = threading.Thread(
            target=_stream_process,
            args=(
                [
                    "dbus-monitor",
                    "--system",
                    "type='signal',interface='org.freedesktop.DBus.Properties',member='PropertiesChanged',arg0='org.bluez.Device1'",
                ],
                stop_event,
                procs,
                procs_lock,
                _on_dbus_line,
                dbus_state.clear,
            ),
            daemon=True,
        )
        t_dbus.start()
        threads.append(t_dbus)

    if not threads:
        print("[bt-watchdog] neither journalctl nor dbus-monitor found; exiting.", file=sys.stderr, flush=True)
        return 1

    print("[bt-watchdog] monitoring Bluetooth HOGP/disconnect events", flush=True)
    while not stop_event.is_set():
        stop_event.wait(0.5)

    with procs_lock:
        for proc in list(procs):
            if proc.poll() is None:
                proc.terminate()

    for thread in threads:
        thread.join(timeout=3.0)

    watchdog.drain_and_cancel()
    return 0


if __name__ == "__main__":
    raise SystemExit(run_forever())
