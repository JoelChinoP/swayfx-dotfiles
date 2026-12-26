#!/usr/bin/env bash
# Exercise the bell without dismissing real notifications or changing modes.
set -euo pipefail
cd "$(dirname "$0")/../../.local/bin"
export SWAYSOCK=test

makoctl() {
    local IFS=' '
    if [[ $* == mode ]]; then
        echo "$mode"
    else
        printf '%s\n' "$*" > "$log"
    fi
}
busctl() { echo "$inbox"; }
pkill() { echo refresh >> "$signals"; }
# Fake bus: the monitor preamble, an unrelated signal, then two closes.
dbus-monitor() {
    [[ $* == *"member='NotificationClosed'"* && $* == *--profile* ]] || return 1
    printf 'sig\t1\t2\torg.freedesktop.DBus\t:1.0\t/\torg.freedesktop.DBus\tNameAcquired\n'
    printf 'sig\t1\t2\t:1.1\t<none>\t/org/freedesktop/Notifications\torg.freedesktop.Notifications\tNotificationClosed\n%.0s' 1 2
}
export -f makoctl busctl pkill dbus-monitor
log=$(mktemp)
XDG_RUNTIME_DIR=$(mktemp -d)
signals=$XDG_RUNTIME_DIR/signals
SWAYSOCK=$XDG_RUNTIME_DIR/sway.sock
trap 'rm -rf "$log" "$XDG_RUNTIME_DIR"' EXIT
export XDG_RUNTIME_DIR signals
export log mode=default inbox='{"data":[[]]}'

./swayfx-waybar-notifications | jq -e '.class == "default"'
./swayfx-waybar-notifications --click
[[ $(<"$log") == "mode -t do-not-disturb" ]]
inbox='{"data":[[{},{}]]}'
./swayfx-waybar-notifications | jq -e '.class == "has-notifications" and (.text | endswith(" 2"))'
./swayfx-waybar-notifications --click
[[ $(<"$log") == "dismiss --all" ]]
./swayfx-waybar-notifications --toggle-dnd
[[ $(<"$log") == "mode -t do-not-disturb" ]]
mode=do-not-disturb
./swayfx-waybar-notifications | jq -e '.class == "dnd"'
./swayfx-waybar-notifications --click
[[ $(<"$log") == "mode -t do-not-disturb" ]]

# The volume OSD stays visible in mako but never counts as unread.
mode=default
inbox='{"data":[[{"app-name":{"type":"s","data":"Volumen"}}]]}'
./swayfx-waybar-notifications | jq -e '.class == "default"'
inbox='{"data":[[{"app-name":{"type":"s","data":"Volumen"}},{"app-name":{"type":"s","data":"Mail"}}]]}'
./swayfx-waybar-notifications | jq -e '.text | endswith(" 1")'

# --watch refreshes on arrival and once per close event, nothing else.
python3 -c 'import socket, sys; socket.socket(socket.AF_UNIX).bind(sys.argv[1])' "$SWAYSOCK"
: > "$signals"
./swayfx-waybar-notifications --watch
[[ $(wc -l < "$signals") -eq 3 ]]
# A second watcher only refreshes: the first one holds the lock.
: > "$signals"
(
    flock -n 9
    ./swayfx-waybar-notifications --watch 9>&-
) 9> "$XDG_RUNTIME_DIR/swayfx-notifications-sway.sock.lock"
[[ $(wc -l < "$signals") -eq 1 ]]
# A watcher that outlives its sway session stops at the next event.
rm "$SWAYSOCK"
: > "$signals"
./swayfx-waybar-notifications --watch
[[ $(wc -l < "$signals") -eq 1 ]]
echo "waybar notifications: ok"
