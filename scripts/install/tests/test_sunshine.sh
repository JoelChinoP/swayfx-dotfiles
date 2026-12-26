#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../../.."
work=$(mktemp -d)
trap 'rm -f "$work"/{swayfx-sunshine,swaymsg,swayfx-refresh-rate,refresh,host,switch-host,recover-host,runs,events,args,created,state,stop,disabled,restored,edited} "$work/.config/swayfx-sunshine/"{peers,devices.json} "$work/.config/swayfx-sunshine/sunshine/"{apps.json,sunshine_state.json}
      rmdir "$work/.config/swayfx-sunshine/sunshine" "$work/.config/swayfx-sunshine" "$work/.config" "$work"' EXIT
export HOME=$work PATH="$work:$PATH" SWAYSOCK="$work/mock" XDG_RUNTIME_DIR="$work"
ln -s "$PWD/scripts/.local/bin/swayfx-sunshine" "$work/swayfx-sunshine"
source scripts/.local/bin/swayfx-sunshine
image=$work/host
helpers=$work
verify_host() { :; }
state=$work/state
refresh_bar() { :; }
notify-send() { :; }
pactl() {
    case "$1" in
        get-default-sink)
            if [[ -f $work/restored ]]; then cat "$work/restored"
            elif [[ -n ${local_sink:-} ]]; then echo "${mock_sink:-headphones}"
            else echo speakers; fi ;;
        set-default-sink) echo "$2" > "$work/restored"; echo "restore $2" >> "$work/events" ;;
        list)
            if [[ $3 == sinks ]]; then printf '58\tspeakers\n82\tsink-sunshine-stereo\n'
            elif [[ ${mock_sink:-} == sink-sunshine-stereo ]]; then printf '11\t58\n12\t82\n'; fi ;;
        move-sink-input) echo "move $2 $3" >> "$work/events" ;;
        -f) echo '[{"index":89,"source":58,"properties":{"application.name":"sunshine","target.object":"sink-sunshine-stereo"}},
                   {"index":90,"source":58,"properties":{"application.name":"other","target.object":"sink-sunshine-stereo"}}]' ;;
        move-source-output) echo "capture $2 $3" >> "$work/events" ;;
    esac
}
cat > "$work/swayfx-refresh-rate" <<'EOF'
#!/bin/bash
rate=''
if [[ -r $HOME/swayfx-mirror.mock ]]; then
    read -r owner rate < "$HOME/swayfx-mirror.mock"
    [[ $owner == "$PPID" ]] || exit 1
fi
echo "$* $rate" >> "$HOME/refresh"
echo "$POWER"
EOF
cat > "$image" <<'EOF'
#!/bin/bash
set -e
printf '%s\n' "$@" "LIBVA=$LIBVA_DRIVERS_PATH" > "$HOME/args"
prep=$(jq -r '.apps[0]["prep-cmd"][0].do // empty' "$XDG_CONFIG_HOME/sunshine/apps.json")
if [[ -n $prep ]]; then
    [[ -f $HOME/disabled ]] || exit 66
    read -ra cmd <<< "$prep"
    SUNSHINE_CLIENT_WIDTH=2560 SUNSHINE_CLIENT_HEIGHT=1440 "${cmd[@]}"
fi
echo "Info: CLIENT CONNECTED"
echo "Debug: Connecting to pulseaudio"
echo "Info: Found default monitor by name: sink-sunshine-stereo.monitor"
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
            active=true
            if [[ -f $work/disabled ]]; then active=false; fi
            if [[ -f $work/created ]]; then extra=',{"name":"HEADLESS-4","active":'"$active"',"current_mode":{"width":2560,"height":1440,"refresh":75000}}'; fi
            echo '[{"name":"Panel","active":true,"focused":true,"current_mode":{"width":1920,"height":1080,"refresh":60001}},{"name":"HEADLESS-1"}'"$extra"']' ;;
        *create_output) touch "$work/created" ;;
        *'HEADLESS-4 disable') if [[ ${stuck:-} != active ]]; then touch "$work/disabled"; fi ;;
        *'HEADLESS-4 enable mode --custom'*)
            if [[ ${stuck:-} != inactive ]]; then rm -f "$work/disabled"; fi
            exit "${mode_result:-0}" ;;
    esac
EOF
chmod +x "$work/swaymsg"
export POWER=ac
(mock_sink=sink-sunshine-stereo; session mirror 192.168.1.20)
grep -qx 'stream_audio=enabled' "$work/args"
grep -qx 'restore speakers' "$work/events"
[[ $(grep -E '^(restore|capture) ' "$work/events" | head -2) == $'restore speakers\ncapture 89 sink-sunshine-stereo.monitor' ]]
grep -qx 'move 12 speakers' "$work/events"
if grep -q '^move 11 ' "$work/events"; then exit 1; fi
rm "$work/restored"
(
    local_sink=''
    pactl() {
        case "$1" in
            get-default-sink) echo sink-sunshine-stereo ;;
            *) exit 77 ;;
        esac
    }
    restore_audio capture
    restore_audio stop
)
(
    local_sink=speakers
    pactl() {
        case "$1" in
            get-default-sink) echo sink-sunshine-stereo ;;
            set-default-sink) return 1 ;;
            *) exit 77 ;;
        esac
    }
    restore_audio stop 2>/dev/null
)
jq -e '.["192.168.1.20"].keyboard == "latam"' "$devices" >/dev/null
[[ ! -e $state ]]
grep -qx 'output_name=Panel' "$work/args"
if grep -q '^max_bitrate=' "$work/args"; then exit 1; fi
grep -qx 'LIBVA=/usr/lib/dri' "$work/args"
grep -q '4617:2:libvirtualhid_Keyboard xkb_layout latam' "$work/events"
export POWER=battery
(session extend)
[[ $(grep -c '^restore ' "$work/events") == 1 ]]
grep -qx 'output_name=HEADLESS-4' "$work/args"
grep -qx -- '-q -- output HEADLESS-4 enable mode --custom 2560x1440@48Hz' "$work/events"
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
grep -qx -- '-q -- output HEADLESS-4 enable mode --custom 2560x1440@75Hz' "$work/events"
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

# A failed Sway transition must abort, not silently stream the focused panel.
for stuck in active inactive; do
    rm -f "$work/created" "$work/disabled"
    set +e
    (set -e; export stuck; session extend)
    result=$?
    set -e
    [[ $result == 1 && $(tail -1 "$work/events") == '-q output HEADLESS-4 unplug' ]]
done
unset stuck
rm -f "$work/created" "$work/disabled" "$work/events"
cat > "$work/switch-host" <<'EOF2'
#!/bin/bash
[[ -f $HOME/disabled ]] || exit 66
for _ in {1..60}; do [[ -e $HOME/state ]] || exit 0; sleep 0.05; done
exit 67
EOF2
chmod +x "$work/switch-host"
(image=$work/switch-host; session extend 192.168.1.20) &
bg=$!
for _ in {1..50}; do grep -q waiting "$state" 2>/dev/null && break; sleep 0.05; done
[[ -f $work/disabled ]] && grep -q waiting "$state" || exit 1
kill -TERM "$bg"
wait "$bg"
[[ ! -e $state && $(tail -1 "$work/events") == '-q output HEADLESS-4 unplug' ]]
if grep -qE 'enable mode|^restore |^move ' "$work/events"; then exit 1; fi
echo "Sunshine inactive wait, cancellation and transition failure cleanup passed"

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

# Fixture: Sunshine pairing state inside the fake $HOME only, never the real one.
clients=$work/.config/swayfx-sunshine/sunshine/sunshine_state.json
uuid_a=0F6C3B9E-2D4A-4E8B-9C1D-7A5E3F2B1C40
uuid_b=8B1E2C3D-4F5A-4B6C-8D7E-9F0A1B2C3D4E
write_clients() {
    jq -n --arg a "$uuid_a" --arg b "$uuid_b" '{root:{uniqueid:"HOST-ID",named_devices:[
        {name:"Phone",cert:"CERT-A",uuid:$a},{name:"Office PC",cert:"CERT-B",uuid:$b}]}}' > "$clients"
}
only_state_files() { [[ $(ls -A "${clients%/*}") == $'apps.json\nsunshine_state.json' ]]; }

# A re-pair duplicate that surfaces mid-session is repaired and the same mode restarts once.
cat > "$work/recover-host" <<'EOF2'
#!/bin/bash
printf '%s\n' "$4" >> "$HOME/runs"
f=$XDG_CONFIG_HOME/sunshine/sunshine_state.json
if [[ $(wc -l < "$HOME/runs") == 1 ]]; then
    jq '.root.named_devices += [.root.named_devices[0] | .uuid = "5D9A7C21-6E3B-4F80-A1B2-C3D4E5F60718"]' "$f" > "$f.new"
    mv "$f.new" "$f"
    echo "Warning: SSL Verification error :: Client certificate identity is not enabled"
    exec sleep 10
fi
# A second rejection without duplicates must not trigger another restart.
echo "Warning: SSL Verification error :: Client certificate identity is not enabled"
echo "Info: CLIENT CONNECTED"
echo "Debug: Session ended"
EOF2
chmod +x "$work/recover-host"
write_clients
rm -f "$work/runs" "$work/events" "$work/created"
(image=$work/recover-host; session mirror 192.168.1.20) 2>/dev/null
[[ $(paste -sd' ' "$work/runs") == 'output_name=Panel output_name=Panel' ]]
jq -e --arg a "$uuid_a" --arg b "$uuid_b" '.root.named_devices | map(.uuid) == [$a, $b]' "$clients" >/dev/null
only_state_files
[[ ! -e $state ]]
echo "Sunshine duplicate recovery during a session passed"

# Cold starts must not replace an existing host identity or client pairing.
auth=$(sha256sum < "$clients")
for _ in 1 2; do
    (session mirror 192.168.1.20)
    [[ $(sha256sum < "$clients") == "$auth" ]]
done
echo "Sunshine pairing persistence across simulated starts passed"

# Exercise systemd's actual address parser without starting a network listener.
if [[ ${SKIP_SYSTEMD_TEST:-0} != 1 ]] && systemctl --user show -p Version --value >/dev/null 2>&1; then
    (
        ip() { echo '[{"dst":"192.168.1.20","dev":"wifi","prefsrc":"192.168.1.10"}]'; }
        sudo() {
            local arg
            [[ $* == *--slice=user.slice* ]] || return 1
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
printf '12345\textend\t192.168.1.20\tconnected\t2560×1440 · 75 Hz\tAudio independiente\n' > "$state"
status | jq -e '.tooltip | contains("Audio independiente")' >/dev/null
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
# Deleting a device profile never touches Moonlight authorization.
write_clients
auth=$(sha256sum < "$clients")
menu 7<<<$'2\n1\n5\n0'
menu 7<<<$'2\n1\n5\n1'
jq -e 'keys == ["192.168.1.20"]' "$devices" >/dev/null
[[ $(sha256sum < "$clients") == "$auth" ]]
echo "Sunshine profile migration, editing, live keyboard and deletion passed"

# Offline client management: main menu 3, clients in file order, confirm 1.
systemctl() { [[ $1 == show ]] && echo "$unit_state"; }
unit_state=inactive
(
    exec 8<"${clients%/*}"
    flock -n 8
    if unpair_client "$uuid_b" 2>/dev/null; then exit 1; fi
)
menu 7<<<$'3'
menu 7<<<$'3\n1\n0'
[[ $(sha256sum < "$clients") == "$auth" ]]
unit_state=active
if (menu 7<<<$'3\n1\n1') 2>/dev/null; then exit 1; fi
if (unpair_client "$uuid_b") 2>/dev/null; then exit 1; fi
[[ $(sha256sum < "$clients") == "$auth" ]]
unit_state=inactive
for unknown in 11111111-2222-4333-8444-555555555555 "$uuid_a\"; true" ''; do
    if (unpair_client "$unknown") 2>/dev/null; then exit 1; fi
done
[[ $(sha256sum < "$clients") == "$auth" ]]
menu 7<<<$'3\n1\n1'
jq -e --arg a "$uuid_a" '.root == {uniqueid:"HOST-ID",named_devices:[{name:"Phone",cert:"CERT-A",uuid:$a}]}' "$clients" >/dev/null
only_state_files
# A repeated unpair or a restart's dedupe leaves the file untouched.
auth=$(sha256sum < "$clients")
if (unpair_client "$uuid_b") 2>/dev/null; then exit 1; fi
dedupe_clients "$clients"
[[ $(sha256sum < "$clients") == "$auth" ]]
unit_state=failed
unpair_client "$uuid_a"
jq -e '.root.named_devices == []' "$clients" >/dev/null
only_state_files
echo "Sunshine offline client unpairing passed"

# Duplicate certificates from re-pairing collapse to one record; disabled wins.
jq -n --arg a "$uuid_a" --arg b "$uuid_b" '{root:{uniqueid:"HOST-ID",named_devices:[
    {name:"Phone",cert:"CERT-A",uuid:$a,enabled:"true"},
    {name:"Office PC",cert:"CERT-B",uuid:$b,enabled:"true"},
    {name:"Phone",cert:"CERT-A",uuid:"5D9A7C21-6E3B-4F80-A1B2-C3D4E5F60718",enabled:"true"},
    {name:"Office PC",cert:"CERT-\r\nB",uuid:"9E8D7C6B-5A49-4382-B1A0-F9E8D7C6B5A4",enabled:false}]}}' > "$clients"
fixture=$(cat "$clients")
unpair_client "$uuid_b"
dedupe_clients "$clients"
jq -e --arg a "$uuid_a" '.root.named_devices | map(.uuid) == [$a]' "$clients" >/dev/null
jq '.root.devices = [{certs:["CERT-A"]}]' <<< "$fixture" > "$clients"
if unpair_client "$uuid_a" 2>/dev/null; then exit 1; fi
printf '%s\n' "$fixture" > "$clients"
dedupe_clients "$clients"
jq -e --arg a "$uuid_a" --arg b "$uuid_b" '.root == {uniqueid:"HOST-ID",named_devices:[
    {name:"Phone",cert:"CERT-A",uuid:$a,enabled:"true"},
    {name:"Office PC",cert:"CERT-B",uuid:$b,enabled:false}]}' "$clients" >/dev/null
only_state_files
before=$(stat -c %Y "$clients"); dedupe_clients "$clients"; [[ $(stat -c %Y "$clients") == "$before" ]]
echo "Sunshine duplicate client repair passed"

# Bash reads scripts lazily: bytes after the dispatcher must never be parsed.
{ cat scripts/.local/bin/swayfx-sunshine; echo fi; } > "$work/edited"
[[ $(bash "$work/edited" --status) == '{"text":""}' ]]
echo "Sunshine survives an edit during a session passed"
