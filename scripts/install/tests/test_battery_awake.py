#!/usr/bin/env python3
"""Check that low battery overrides Awake, using only mocked system commands."""

import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import time


source = Path(__file__).resolve().parents[2] / ".local/bin/swayfx-battery-alert"
# PATH holds only these tools and the mocks, so nothing can reach the session.
TOOLS = ("bash", "awk", "cat", "dirname", "grep", "readlink", "rm", "setsid",
         "sleep", "timeout")
MOCKS = {
    "swayfx-keep-awake": 'echo "awake $*" >> "$T/log"; [ -e "$T/stuck" ] || rm -f "$T/awake"',
    "systemd-inhibit": '''if [ "$1" = --list ]; then
    [ ! -e "$T/awake" ] || echo swayfx-keep-awake
    exit 0
fi
echo "lid held" >> "$T/log"
trap 'kill $!; echo "lid released" >> "$T/log"; exit' TERM
sleep 20 & wait''',
    "systemctl": 'echo "systemctl $*" >> "$T/log"',
    "busctl": "echo 's \"yes\"'",
    "notify-send": 'echo "notify $*" >> "$T/log"; echo 1',
    "logger": ":",
    "pgrep": "exit 1",
}


def scenario(levels, awake, expect, dry=False, stuck=False, charger=False, delay=1):
    """Feed successive battery levels and return the log up to `expect`."""
    with tempfile.TemporaryDirectory(prefix="battery-awake-test-") as directory:
        root = Path(directory)
        for tool in TOOLS:
            (root / tool).symlink_to(shutil.which(tool))
        for name, body in MOCKS.items():
            (root / name).write_text(f"#!{shutil.which('bash')}\n{body}\n")
            (root / name).chmod(0o755)
        script = shutil.copy(source, root / source.name)
        battery, adapter = root / "power/BAT0", root / "power/AC0"
        battery.mkdir(parents=True)
        adapter.mkdir()
        (battery / "type").write_text("Battery\n")
        (battery / "status").write_text("Discharging\n")
        (battery / "capacity").write_text(f"{levels[0]}\n")
        (adapter / "type").write_text("Mains\n")
        (adapter / "online").write_text("0\n")
        log = root / "log"
        log.touch()
        if awake:
            (root / "awake").touch()
        if stuck:
            (root / "stuck").touch()
        env = {"PATH": str(root), "T": str(root), "LC_ALL": "C.UTF-8",
               "POWER_SUPPLY_DIR": str(root / "power"), "WATCH_INTERVAL": "1",
               "SLEEP_DELAY": str(delay), "CRITICAL_DELAY": "1", "WAKE_DELAY": "1",
               "SWAYFX_BATTERY_DRY_RUN": str(int(dry))}
        with log.open("a") as output:
            process = subprocess.Popen([str(root / "bash"), script], env=env,
                                       stdout=output, stderr=output)
            try:
                for level in levels[1:]:
                    time.sleep(1.5)
                    if level == "awake":
                        (root / "awake").touch()
                        continue
                    capacity = battery / "capacity.new"
                    capacity.write_text(f"{level}\n")
                    capacity.replace(battery / "capacity")
                if charger:
                    time.sleep(1.5)
                    (adapter / "online").write_text("1\n")
                deadline = time.monotonic() + 12
                while expect not in log.read_text():
                    assert process.poll() is None, log.read_text()
                    assert time.monotonic() < deadline, f"no {expect!r}:\n{log.read_text()}"
                    time.sleep(0.05)
                time.sleep(0.5)
            finally:
                process.terminate()
                process.wait(5)
        return log.read_text()


def ordered(text, *parts):
    position = -1
    for part in parts:
        position = text.find(part, position + 1)
        assert position >= 0, f"missing or out of order: {part!r}\n{text}"


ordered(scenario([11, 10], True, "systemctl sleep"),
        "lid held", "awake --stop", "suspenderá", "systemctl sleep", "lid released")

result = scenario([11, 10], False, "systemctl sleep")
assert "awake --stop" not in result and "lid held" not in result, result

ordered(scenario([9], True, "systemctl sleep"), "awake --stop", "systemctl sleep")
ordered(scenario([9, "awake"], False, "systemctl sleep"), "notify", "awake --stop", "systemctl sleep")

result = scenario([9], False, "notify")
assert "suspenderá" not in result and "systemctl" not in result, result

result = scenario([5], True, "systemctl hibernate")
ordered(result, "lid held", "awake --stop", "systemctl hibernate", "lid released")
assert "systemctl sleep" not in result, result

# Falling to 5% during the 10% countdown keeps the lid held until hibernation.
result = scenario([11, 10, 5], True, "systemctl hibernate", delay=8)
ordered(result, "lid held", "suspenderá", "systemctl hibernate", "lid released")
assert result.count("lid held") == 1 and "systemctl sleep" not in result, result

result = scenario([11, 10], True, "Cargador conectado", delay=8, charger=True)
ordered(result, "awake --stop", "Cargador conectado", "lid released")
assert "systemctl" not in result, result

# A failed stop must not prevent the sleep.
ordered(scenario([11, 10], True, "systemctl sleep", stuck=True),
        "awake --stop", "systemctl sleep")

result = scenario([11, 10], True, "ACTION sleep", dry=True)
ordered(result, "ACTION stop-awake", "ACTION sleep")
for forbidden in ("awake --stop", "systemctl", "lid held"):
    assert forbidden not in result, result

print("battery awake checks passed")
