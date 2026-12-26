#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../../.."
mock_tailscale() {
    case "$*" in
        'status --json') echo '{"BackendState":"Running"}' ;;
        'debug prefs') echo '{"OperatorUser":"joel"}' ;;
        'set --ssh') echo "$*"; [[ ${FAIL_SSH:-0} == 0 ]] ;;
        *) echo "$*" ;;
    esac
}
export -f mock_tailscale
wrapper=$(sed 's|^TAILSCALE=/usr/bin/tailscale$|TAILSCALE=mock_tailscale|' scripts/.local/bin/tailscale)
[[ $wrapper == *TAILSCALE=mock_tailscale* && $wrapper != */usr/bin/tailscale* ]]
[[ $(XDG_CONFIG_HOME=/nonexistent bash -c "$wrapper" tailscale up) == $'up\nset --ssh' ]]
[[ $(XDG_CONFIG_HOME=/nonexistent bash -c "$wrapper" tailscale down) == $'set --ssh=false\ndown' ]]
if output=$(FAIL_SSH=1 bash -c "$wrapper" tailscale up); then exit 1; fi
[[ $output == $'up\nset --ssh\ndown' ]]
echo "SSH-only Tailscale lifecycle passed"

(
    swaymsg() { echo "$inputs"; }
    export -f swaymsg
    pad() { inputs=$1 bash scripts/.local/bin/swayfx-waybar-touchpad | jq -r '.class + " " + (.tooltip | split("\n")[1] // "")'; }
    mouse='{"type":"pointer","name":"USB Mouse","libinput":{"send_events":"enabled"}}'
    virtual='{"type":"pointer","name":"Virtual pointer","libinput":{"send_events":"enabled"}}'
    touchpad() { echo "{\"type\":\"touchpad\",\"libinput\":{\"send_events\":\"$1\"}}"; }
    auto=$(touchpad disabled_on_external_mouse)
    [[ $(pad '[]') == 'absent ' ]]
    [[ $(pad 'broken') == 'error ' ]]
    [[ $(pad "[$(touchpad enabled),$mouse]") == 'on Right-click: auto mode' ]]
    [[ $(pad "[$(touchpad disabled)]") == 'off Right-click: auto mode' ]]
    [[ $(pad "[$auto,$mouse]") == 'off Auto: mouse connected' ]]
    [[ $(pad "[$auto,$virtual]") == 'on Auto: no mouse connected' ]]
    echo "Touchpad indicator states passed"
)

(
    # Mirror holds its rate whatever the supply; a dead owner must be ignored.
    tmp=$(mktemp -d)
    trap 'rm -f "$tmp/swayfx-mirror.sock"; rmdir "$tmp"' EXIT
    export XDG_RUNTIME_DIR=$tmp SWAYSOCK=/mock/sock
    swaymsg() {
        if [[ $1 == -t ]]; then
            echo '[{"name":"eDP-1","active":true,"current_mode":{"width":1920,"height":1080,"refresh":'"$now"'},"modes":[{"width":1920,"height":1080,"refresh":48003},{"width":1920,"height":1080,"refresh":60001}]}]'
        else
            local IFS=' '
            echo "$*" >&3
        fi
    }
    export -f swaymsg
    # Same power rate on both supplies keeps the test independent of the charger.
    rate() { now=$1 AC_REFRESH_MHZ=$2 BATTERY_REFRESH_MHZ=$2 bash scripts/.local/bin/swayfx-refresh-rate --once 3>&1 2>/dev/null; }
    [[ $(rate 60001 48000) == 'output eDP-1 mode 1920x1080@48.003Hz' ]]
    printf '%s\t60000\n' "$BASHPID" > "$tmp/swayfx-mirror.sock"
    [[ -z $(rate 60001 48000) ]]
    [[ $(rate 48003 48000) == 'output eDP-1 mode 1920x1080@60.001Hz' ]]
    sleep 0 & dead=$!; wait "$dead"
    printf '%s\t60000\n' "$dead" > "$tmp/swayfx-mirror.sock"
    [[ $(rate 60001 48000) == 'output eDP-1 mode 1920x1080@48.003Hz' ]]
    printf 'x\t99999\n' > "$tmp/swayfx-mirror.sock"
    [[ $(rate 60001 48000) == 'output eDP-1 mode 1920x1080@48.003Hz' ]]
    echo "Panel refresh ownership passed"
)

(
    # The image branch uses exec, so mock the binary, not a shell function.
    tmp=$(mktemp -d)
    trap 'rm -f "$tmp/cliphist"; rmdir "$tmp"' EXIT
    printf '#!/bin/sh\nwc -c\n' > "$tmp/cliphist"
    chmod +x "$tmp/cliphist"
    export PATH="$tmp:$PATH" CLIPBOARD_STATE=data
    store=scripts/.local/bin/swayfx-cliphist-store
    for type in text image; do
        stored=$(printf 'fake-data' | CLIPBOARD_STATE=sensitive bash "$store" "$type")
        [[ -z $stored ]]
        stored=$(printf 'fake-data' | bash "$store" "$type")
        [[ $stored == 9 ]]
    done
    stored=$(head -c 1048576 /dev/zero | tr '\0' x | bash "$store" text)
    [[ $stored == 1048576 ]]
    echo "Clipboard sensitive text/image, normal copies and 1 MiB passed"
)

# Exercise the host script with simulated time, network and privileged operations.
dns_test() (
    attempts=0 linked=no restored=no
    sudo() {
        case "$1" in
            mktemp) echo /mock ;;
            ln) linked=yes ;;
            cp) if [[ $2 == -a && $3 == --remove-destination ]]; then restored=yes; fi ;;
            systemctl) : ;;
            *) return 1 ;;
        esac
    }
    readlink() { if [[ $linked == yes ]]; then echo /run/systemd/resolve/stub-resolv.conf; else echo /etc/resolv.conf; fi; }
    resolvectl() { echo 'resolv.conf mode: stub'; }
    sleep() { SECONDS=$((SECONDS + 1)); }
    timeout() { (( ++attempts >= ready )); }
    trap '[[ $restored == "$expected" && $attempts -gt 1 ]] || exit 99' EXIT
    source scripts/install/reconcile-host.sh --dns-only
)
ready=6 expected=no dns_test
rc=0
ready=100 expected=yes dns_test 2>/dev/null || rc=$?
[[ $rc == 1 ]]
echo "Delayed Wi-Fi and DNS rollback passed"
