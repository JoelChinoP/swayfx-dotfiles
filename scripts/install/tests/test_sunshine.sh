#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../../.."
work=$(mktemp -d)
trap 'rm -f "$work"/{swayfx-sunshine,swaymsg,swayfx-refresh-rate,refresh,host,switch-host,runs,events,args,created,state,stop} "$work/.config/swayfx-sunshine/"{peers,devices.json} "$work/.config/swayfx-sunshine/sunshine/apps.json"
      rmdir "$work/.config/swayfx-sunshine/sunshine" "$work/.config/swayfx-sunshine" "$work/.config" "$work"' EXIT
export HOME=$work PATH="$work:$PATH" SWAYSOCK="$work/mock"
ln -s "$PWD/scripts/.local/bin/swayfx-sunshine" "$work/swayfx-sunshine"
source scripts/.local/bin/swayfx-sunshine
image=$work/host
helpers=$work
verify_host() { :; }
state=$work/state
refresh_bar() { :; }
printf '%s\n' '#!/bin/bash' 'echo "$* ${BATTERY_REFRESH_MHZ:-}" >> "$HOME/refresh"' 'echo "$POWER"' > "$work/swayfx-refresh-rate"
cat > "$image" <<'EOF'
#!/bin/bash
set -e
printf '%s\n' "$@" "LIBVA=$LIBVA_DRIVERS_PATH" > "$HOME/args"
prep=$(jq -r '.apps[0]["prep-cmd"][0].do // empty' "$XDG_CONFIG_HOME/sunshine/apps.json")
if [[ -n $prep ]]; then
    read -ra cmd <<< "$prep"
    SUNSHINE_CLIENT_WIDTH=2560 SUNSHINE_CLIENT_HEIGHT=1440 "${cmd[@]}"
fi
echo "Info: CLIENT CONNECTED"
echo "Debug: Session ended"
exit 42
EOF
chmod +x "$image" "$work/swayfx-refresh-rate"
cat > "$work/swaymsg" <<'EOF'
#!/bin/bash
    work=$HOME
    echo "$*" >> "$work/events"
    case "$*" in
        *get_outputs)
            extra=''
            if [[ -f $work/created ]]; then extra=',{"name":"HEADLESS-4","current_mode":{"width":2560,"height":1440,"refresh":75000}}'; fi
            echo '[{"name":"Panel","active":true,"focused":true,"current_mode":{"width":1920,"height":1080,"refresh":60001}},{"name":"HEADLESS-1"}'"$extra"']' ;;
        *create_output) touch "$work/created" ;;
        *--custom*) exit "${mode_result:-0}" ;;
    esac
EOF
chmod +x "$work/swaymsg"
export POWER=ac
(session mirror 192.168.1.20)
jq -e '.["192.168.1.20"].keyboard == "latam"' "$devices" >/dev/null
[[ ! -e $state ]]
grep -qx 'output_name=Panel' "$work/args"
if grep -q '^max_bitrate=' "$work/args"; then exit 1; fi
grep -qx 'LIBVA=/usr/lib/dri' "$work/args"
grep -q '4617:2:libvirtualhid_Keyboard xkb_layout latam' "$work/events"
export POWER=battery
(session extend)
grep -qx 'output_name=HEADLESS-4' "$work/args"
grep -qx -- '-q -- output HEADLESS-4 mode --custom 2560x1440@48Hz' "$work/events"
[[ $(tail -1 "$work/events") == '-q output HEADLESS-4 unplug' ]]
rm "$work/created"
export mode_result=7
set +e
(set -e; session extend)
result=$?
set -e
[[ $result == 7 && $(tail -1 "$work/events") == '-q output HEADLESS-4 unplug' ]]
sudo() { exit 99; }
for invalid in 0.0.0.0 127.0.0.1 8.8.8.8 192.168.0.1/24; do
    if (launch mirror "$invalid") 2>/dev/null; then exit 1; fi
done
# Explicit quality overrides the power source; fluid mirror lifts and restores the panel.
export POWER=ac
rm -f "$work/created"; unset mode_result
(session extend '' saver)
[[ $(grep -c '2560x1440@48Hz' "$work/events") == 3 ]]
rm "$work/created"
(session extend '' fluid)
grep -qx -- '-q -- output HEADLESS-4 mode --custom 2560x1440@75Hz' "$work/events"
if SUNSHINE_CLIENT_WIDTH='2560;exit' SUNSHINE_CLIENT_HEIGHT=1440 swayfx-sunshine --resize HEADLESS-4 75 2>/dev/null; then exit 1; fi
if SUNSHINE_CLIENT_WIDTH=2560 SUNSHINE_CLIENT_HEIGHT=1440 swayfx-sunshine --resize eDP-1 75 2>/dev/null; then exit 1; fi
(output=HEADLESS-4; publish extend 192.168.1.20 connected)
grep -q '2560×1440 · 75 Hz' "$state"
rm "$state" "$work/refresh"
(session mirror '' saver)
[[ $(paste -sd'|' "$work/refresh") == '--once 48000|--once ' ]]
export POWER=battery
rm -f "$work/refresh"
(session mirror '' fluid)
[[ $(paste -sd'|' "$work/refresh") == '--once 60000|--once ' ]]
echo "Sunshine mirror, extended output ownership, power profiles and cleanup passed"

# A USR1 from the menu restarts Sunshine in the other mode within one unit.
cat > "$work/switch-host" <<'EOF2'
#!/bin/bash
printf '%s\n' "$4" >> "$HOME/runs"
echo "Info: CLIENT CONNECTED"
if [[ $(wc -l < "$HOME/runs") == 1 ]]; then exec sleep 30; fi
echo "Info: CLIENT DISCONNECTED"
EOF2
chmod +x "$work/switch-host"
rm -f "$work/events" "$work/created"; unset mode_result
(image=$work/switch-host; session mirror 192.168.1.20) &
bg=$!
for _ in {1..50}; do grep -q connected "$state" 2>/dev/null && break; sleep 0.1; done
kill -USR1 "$bg"
wait "$bg"
[[ $(paste -sd' ' "$work/runs") == 'output_name=Panel output_name=HEADLESS-4' ]]
[[ $(tail -1 "$work/events") == '-q output HEADLESS-4 unplug' && ! -e $state ]]
echo "Sunshine mode switch without reconnect authorization passed"

# Exercise systemd's actual address parser without starting a network listener.
if systemctl --user show -p Version --value >/dev/null 2>&1; then
    (
        ip() { echo '[{"dst":"192.168.1.20","dev":"wifi","prefsrc":"192.168.1.10"}]'; }
        sudo() {
            local arg
            for arg in "$@"; do
                if [[ $arg == IPAddressAllow=* ]]; then
                    systemd-run --user --wait --collect -p IPAddressDeny=any -p "$arg" /usr/bin/true
                    return
                fi
            done
            return 1
        }
        export SWAYSOCK=mock WAYLAND_DISPLAY=mock
        launch mirror 192.168.1.20
    )
fi

systemctl() { echo 12345; }
kill() { local IFS=" "; echo "$*" > "$work/stop"; }
fuzzel() { cat >/dev/null; echo "$choice_mock"; }
printf '12345\textend\t192.168.1.20\tconnected\t2560×1440 · 75 Hz\n' > "$state"
status | jq -e '.class == "connected" and (.tooltip | contains("2560×1440 · 75 Hz\n192.168.1.20"))' >/dev/null
choice_mock=0 menu --stop
[[ ! -e $work/stop ]]
choice_mock=1 menu --stop
[[ $(cat "$work/stop") == '-USR1 12345' ]]
choice_mock=2 menu --stop
[[ $(cat "$work/stop") == '-TERM 12345' ]]
rm "$state"
status | jq -e '.text == ""' >/dev/null
echo "Sunshine indicator and stop confirmation passed"

# Feed the menu one response per prompt, including nested pick subshells.
fuzzel() { cat >/dev/null; read -r answer <&7 && echo "$answer"; }
launch() { local IFS=' '; echo "$*"; }
rm "$devices"
echo 192.168.1.20 > "$history"
[[ $(menu 7<<<$'1\n1\n192.168.1.21\n2\n1\nOffice PC\n4\n1\n0') == 'extend 192.168.1.21 fluid' ]]
jq -e 'length == 2 and .["192.168.1.21"] == {name:"Office PC", keyboard:"us-intl", quality:"fluid"}' "$devices" >/dev/null
if (save_device 192.168.1.21 192.168.1.20 Other us auto) 2>/dev/null; then exit 1; fi
if (save_device '' 192.168.1.999 Other us auto) 2>/dev/null; then exit 1; fi
if apply_keyboard 'us; exit'; then exit 1; fi
menu 7<<<$'2\n1\n2\n192.168.1.22\n3\n0\n0'
jq -e 'has("192.168.1.21") == false and .["192.168.1.22"].keyboard == "us"' "$devices" >/dev/null
printf '12345\textend\t192.168.1.22\tconnected\n' > "$state"
menu --stop 7<<<$'3\n3'
grep -q '4617:2:libvirtualhid_Keyboard xkb_layout es' "$work/events"
jq -e '.["192.168.1.22"] == {name:"Office PC", keyboard:"es", quality:"fluid"}' "$devices" >/dev/null
menu --stop 7<<<$'3\n1'
grep -q 'libvirtualhid_Keyboard xkb_layout us; input 4617:2:libvirtualhid_Keyboard xkb_variant altgr-intl$' "$work/events"
jq -e '.["192.168.1.22"].keyboard == "us-altgr-intl"' "$devices" >/dev/null
rm "$state"
menu 7<<<$'2\n1\n5\n0'
menu 7<<<$'2\n1\n5\n1'
jq -e 'keys == ["192.168.1.20"]' "$devices" >/dev/null
echo "Sunshine profile migration, editing, live keyboard and deletion passed"
