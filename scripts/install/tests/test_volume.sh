#!/usr/bin/env bash
# Exercise swayfx-volume with mocks: no real sink, notice or service is touched.
set -euo pipefail
cd "$(dirname "$0")/../../.."
work=$(mktemp -d)
trap 'rm -f "$work"/{pactl,notify-send,wpctl,swayfx-volume,log}; rmdir "$work"' EXIT
export work PATH="$work:$PATH"
cp scripts/.local/bin/swayfx-volume "$work/swayfx-volume"

cat > "$work/wpctl" <<'EOF'
#!/bin/bash
case "$*" in
    'inspect @DEFAULT_AUDIO_SINK@') echo 'id 77, type PipeWire:Interface:Node' ;;
    *) echo "$*" >> "$work/log" ;;
esac
EOF
cat > "$work/pactl" <<'EOF'
#!/bin/bash
[[ $* == '--format=json list sinks' ]] || exit 1
printf '[{"properties":{"object.id":"82"}},{"properties":{"object.id":"77"},"description":"Audio Interno","mute":%s,"volume":{"mono":{"value_percent":"60%%"}}}]\n' "${muted:-false}"
EOF
printf '%s\n' '#!/bin/bash' 'printf "%s|" "$@" >> "$work/log"; echo >> "$work/log"' > "$work/notify-send"
chmod +x "$work"/{pactl,notify-send,wpctl}

swayfx-volume up
grep -qx 'set-volume -l 1.0 77 5%+' "$work/log"
tail -n1 "$work/log" | grep -qF 'string:x-canonical-private-synchronous:volume|-h|int:value:60|--|Volumen: 60%|Audio Interno|'
tail -n1 "$work/log" | grep -qF -- '-t|1500|'
swayfx-volume down
grep -qx 'set-volume 77 5%-' "$work/log"
muted=true swayfx-volume mute
grep -qx 'set-mute 77 toggle' "$work/log"
tail -n1 "$work/log" | grep -qF 'Silenciado · 60%|Audio Interno|'
if swayfx-volume bogus 2>/dev/null; then exit 1; fi
echo ok
