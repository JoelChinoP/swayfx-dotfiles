#!/usr/bin/env python3
"""Exercise Awake with a simulated boot clock, power supplies and Sway events."""

import json
import os
from pathlib import Path
import shutil
import socket
import subprocess
import tempfile
import time


source = Path(__file__).resolve().parents[2] / ".local/bin/swayfx-keep-awake"
with tempfile.TemporaryDirectory(prefix="awake-budget-") as directory, socket.socket(socket.AF_UNIX) as sock:
    root = Path(directory)
    sock.bind(str(root / "socket"))
    env = dict(PATH=directory, XDG_RUNTIME_DIR=directory, SWAYSOCK=str(root / "socket"),
               T=directory, POWER_SUPPLY_DIR=str(root / "power"), LC_ALL="C.UTF-8")
    for tool in ("bash", "flock", "sleep", "jq", "ps", "pgrep", "true"):
        (root / tool).symlink_to(shutil.which(tool))
    mocks = {
        "busctl": '''if [[ $5 == PreparingForSleep ]]; then
    if [[ -e $T/preparing ]]; then echo "b true"; else echo "b false"; fi
else
    echo "b $(<"$T/closed")"
fi''',
        "systemd-inhibit": 'shift 4; "$@" & wait',
        "swaymsg": """
case "$1" in
    -m) echo $$ > "$T/subscriber"
        while read -r tick; do echo "{ \\"payload\\": \\"$tick\\" }"; done < "$T/events" ;;
    -q) echo "$4" > "$T/events" ;;
    -r) echo '[]' ;;
esac""",
        "notify-send": 'echo "$*" >> "$T/log"; if [[ $1 == -p ]]; then echo 42; fi',
        "makoctl": 'echo "$*" >> "$T/log"',
        "systemctl": 'echo "request $*" >> "$T/log"',
        "pkill": '[[ $1 == -RTMIN+5 ]] && exit 0; kill "$(<"$T/subscriber")"',
    }
    for name, body in mocks.items():
        (root / name).write_text("#!/bin/bash\n" + body + "\n")
        (root / name).chmod(0o755)
    script = root / source.name
    script.write_text(source.read_text().replace("/proc/uptime", '"$T/uptime"'))
    script.chmod(0o755)
    os.mkfifo(root / "events")
    ac = root / "power/AC/online"
    level = root / "power/BAT/capacity"
    for path, kind in ((ac, "Mains"), (level, "Battery")):
        path.parent.mkdir(parents=True)
        (path.parent / "type").write_text(kind)
    level.write_text("75")
    ac.write_text("1")
    log = root / "log"
    log.touch()
    lid = root / "closed"
    lid.write_text("false")
    lock = root / "swayfx-keep-awake.lock"

    def run(action):
        return subprocess.check_output([script, action], env=env, text=True, timeout=3)

    def expect(state):
        end = time.monotonic() + 3
        while time.monotonic() < end:
            if lock.exists() and lock.read_text().split()[1:] == state.split():
                return
            time.sleep(0.02)
        raise AssertionError((state, lock.read_text(), log.read_text()))

    def tick(now, action=None):
        (root / "uptime").write_text(f"{now}.00 0.00\n")
        if action:
            run(action)
        else:
            events.write("tick\n")
            events.flush()

    with open(os.open(root / "events", os.O_RDWR), "w") as events:
        tick(100)
        proc = subprocess.Popen([script], env=env, stdout=subprocess.DEVNULL)
        try:
            expect("ac 0 7200")
            ac.write_text("0")
            tick(105)
            expect("on 14505 7200")
            lid.write_text("true")
            tick(1000, "--lid-closed")
            expect("on 8200 7200")
            lid.write_text("false")
            tick(4600, "--lid-open")
            expect("on 14505 3600")
            lid.write_text("true")
            tick(5000, "--lid-closed")
            expect("on 8600 3600")
            tick(7700)
            expect("warning 8600 900")
            assert json.loads(run("--status"))["class"] == "warning"
            tick(7710, "--renew")
            tick(7720)
            assert log.read_text().count("Quedan") == 1
            ac.write_text("1")
            tick(7800)
            expect("ac 0 7200")
            assert "dismiss -n 42" in log.read_text()
            ac.write_text("0")
            # Resume after a long sleep started on AC and unplugged while asleep.
            tick(27805)
            expect("on 35005 7200")
            tick(35005)
            assert proc.wait(3) == 0
            assert log.read_text().count("request --check-inhibitors=yes sleep") == 1
        finally:
            if proc.poll() is None:
                proc.terminate()
                proc.wait(3)

        # If logind already started sleep, do not submit a second request.
        (root / "preparing").touch()
        tick(36000)
        proc = subprocess.Popen([script], env=env, stdout=subprocess.DEVNULL)
        try:
            expect("on 43200 7200")
            tick(43200)
            assert proc.wait(3) == 0
            assert log.read_text().count("request ") == 1
        finally:
            if proc.poll() is None:
                proc.terminate()
                proc.wait(3)
        (root / "preparing").unlink()
        lid.write_text("false")
        tick(20000)
        proc = subprocess.Popen([script], env=env, stdout=subprocess.DEVNULL)
        try:
            expect("on 34400 7200")
            tick(33500)
            expect("warning 34400 7200")
            tick(33501, "--renew")
            expect("on 47901 7200")
            assert "4h 00min" in json.loads(run("--status"))["tooltip"]
            tick(47901)
            assert proc.wait(3) == 0
            assert log.read_text().count("request ") == 1
        finally:
            if proc.poll() is None:
                proc.terminate()
                proc.wait(3)

        # Manual stop should end only the subscriber, not trigger sleep.
        tick(50000)
        proc = subprocess.Popen([script], env=env, stdout=subprocess.DEVNULL)
        try:
            expect("on 64400 7200")
            run("--stop")
            assert proc.wait(3) == 0
            assert log.read_text().count("request ") == 1
        finally:
            if proc.poll() is None:
                proc.terminate()
                proc.wait(3)

        level.write_text("10")
        assert subprocess.run([script], env=env, timeout=3).returncode == 1
        assert json.loads(run("--status"))["class"] == "off"
    print("Awake budget checks passed")
