#!/usr/bin/env python3
"""Check lid actions without touching the real compositor or idle daemon."""

import fcntl
import json
import os
from pathlib import Path
import subprocess
import tempfile


script = Path(__file__).resolve().parents[2] / ".local/bin/swayfx-keep-awake"
with tempfile.TemporaryDirectory(prefix="awake-test-") as directory:
    root = Path(directory)
    log = root / "commands"
    outputs = root / "outputs.json"
    outputs.write_text(json.dumps([
        {"name": "eDP-1", "active": True},
        {"name": "HDMI-A-1", "active": True},
        {"name": "DP-1", "active": True},
        {"name": "LVDS-1", "active": False},
    ]))
    mock = root / "swaymsg"
    mock.write_text("""#!/bin/sh
if [ "$1" = '-r' ]; then
    cat "$TEST_OUTPUTS"
else
    printf '%s\n' "$*" >> "$TEST_LOG"
fi
""")
    mock.chmod(0o755)
    env = dict(os.environ, PATH=f"{root}:{os.environ['PATH']}",
               XDG_RUNTIME_DIR=str(root), SWAYSOCK=str(root / "socket"), TEST_OUTPUTS=str(outputs),
               TEST_LOG=str(log))

    def run(action, check=True):
        return subprocess.run(["bash", str(script), action], env=env,
                              check=check, capture_output=True, text=True)

    inactive = json.loads(run("--status").stdout)
    assert inactive["text"] and inactive["class"] == "off"
    run("--lid-closed")
    assert not log.exists(), "Closing the lid outside awake must not change power"
    with (root / "swayfx-keep-awake.lock").open("w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        run("--lid-closed")
        run("--lid-open")
    run("--lid-open")
    assert json.loads(run("--status").stdout) == inactive, "A leftover lock must not enable Awake"
    assert log.read_text().splitlines() == [
        "output eDP-1 power off",
        "output eDP-1 power on",
        "output eDP-1 power on",
    ], "Only active internal panels should change, including recovery after awake"
    outputs.write_text("invalid JSON")
    assert run("--lid-open", check=False).returncode != 0
    print("awake lid checks passed")
