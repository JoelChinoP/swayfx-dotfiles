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
pkill() { :; }
export -f makoctl busctl pkill
log=$(mktemp)
trap 'rm -f "$log"' EXIT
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
