#!/usr/bin/env bash
# Workspace crossfade regression test, on an isolated headless sway.
# Usage: test-fade.sh [sway-binary]     (KEEP=1 keeps the temp directory)
# Exit: 0 = no wallpaper bleed, 1 = regression, 2 = the test could not run.
set -euo pipefail

sway=$(realpath "${1:-/usr/bin/sway}")
tmp=$(mktemp -d "${TMPDIR:-/tmp/opencode}/fade-test.XXXXXX")
mkdir -m 700 "$tmp/run" "$tmp/home"
pid=

cleanup() {
	if [[ -n $pid ]]; then
		kill "$pid" 2>/dev/null || true
		wait "$pid" 2>/dev/null || true
	fi
	if [[ -n ${KEEP:-} ]]; then echo "kept: $tmp"; else rm -r -- "$tmp"; fi
}
trap cleanup EXIT
blocked() { echo "BLOCKED: $*" >&2; tail -n 20 "$tmp/sway.log" >&2 || true; exit 2; }

cat >"$tmp/window.py" <<'EOF'
import sys
import gi
gi.require_version("Gtk", "4.0")
gi.require_version("Gdk", "4.0")
from gi.repository import Gdk, GLib, Gtk
Gtk.init()
css = Gtk.CssProvider()
css.load_from_string("window { background: %s; }" % sys.argv[1])
Gtk.StyleContext.add_provider_for_display(Gdk.Display.get_default(), css, 900)
win = Gtk.Window(decorated=False)
win.present()
GLib.MainLoop().run()
EOF

cat >"$tmp/config" <<'EOF'
xwayland disable
output * mode --custom 640x480@60Hz
output * bg #00ff00 solid_color
default_border none
gaps inner 0
animation_duration_ms 250
EOF

# env -i drops the host WAYLAND_DISPLAY, SWAYSOCK and D-Bus address.
clean=(env -i "PATH=$PATH" "HOME=$tmp/home" "XDG_RUNTIME_DIR=$tmp/run" LANG=C.UTF-8
	"LD_LIBRARY_PATH=${LD_LIBRARY_PATH:-}" "SWAYSOCK=$tmp/run/sway.sock"
	DBUS_SESSION_BUS_ADDRESS=unix:path=/nonexistent)

"${clean[@]}" WLR_BACKENDS=headless WLR_HEADLESS_OUTPUTS=1 WLR_LIBINPUT_NO_DEVICES=1 \
	WLR_RENDERER=gles2 WLR_RENDER_DRM_DEVICE="${WLR_RENDER_DRM_DEVICE:-/dev/dri/renderD128}" \
	GDK_BACKEND=wayland GSK_RENDERER=cairo GSETTINGS_BACKEND=memory \
	"$sway" -c "$tmp/config" >"$tmp/sway.log" 2>&1 &
pid=$!

for _ in {1..100}; do
	[[ -S $tmp/run/sway.sock ]] && break
	kill -0 "$pid" 2>/dev/null || blocked "sway exited at startup"
	sleep 0.1
done
[[ -S $tmp/run/sway.sock ]] || blocked "no IPC socket"
for display in "$tmp"/run/wayland-*; do [[ -S $display ]] && break; done
[[ -S $display ]] || blocked "no Wayland socket"

msg() { "${clean[@]}" swaymsg -q -- "$@" || blocked "swaymsg $*"; }
# Center pixel as "R G B".
pixel() {
	"${clean[@]}" WAYLAND_DISPLAY="${display##*/}" grim -t ppm -g '320,240 1x1' - |
		tail -c 3 | od -An -tu1 | xargs
}
wait_color() {
	local got=
	for _ in {1..100}; do
		got=$(pixel) || got=
		[[ $got == "$1" ]] && return 0
		sleep 0.1
	done
	echo "expected $1, last pixel: $got" >&2
	return 1
}

red='255 0 0' blue='0 0 255' green='0 255 0'
wait_color "$green" || blocked "wallpaper not shown"
msg workspace 1
msg exec "python3 $tmp/window.py '#ff0000'"
wait_color "$red" || blocked "red window not shown"
msg workspace 4
wait_color "$green" || blocked "empty workspace 4 not shown"
msg exec "python3 $tmp/window.py '#0000ff'"
wait_color "$blue" || blocked "blue window not shown"

status=0
# Both directions: the result may depend on the workspace stacking order.
check() {
	local ws=$1 target=$2 r g b max_green=0 mid=0 sum_err=0 err worst=
	msg workspace "$ws"
	for _ in {1..60}; do
		read -r r g b <<<"$(pixel)" || blocked "grim failed"
		[[ -n $b ]] || blocked "grim returned no pixel"
		if ((g > max_green)); then max_green=$g worst="$r $g $b"; fi
		if ((r >= 64 && r <= 191 && b >= 64 && b <= 191)); then mid=$((mid + 1)); fi
		err=$((r + b - 255)); err=${err#-}
		if ((err > sum_err)); then sum_err=$err; fi
		[[ "$r $g $b" == "$target" ]] && break
	done
	local result=PASS
	if ((mid == 0 || max_green > 8 || sum_err > 12)); then result=FAIL status=1; fi
	if ! wait_color "$target"; then result=FAIL status=1; fi
	echo "$result to workspace $ws: midway samples=$mid, max green=$max_green (rgb ${worst:-none}), max |R+B-255|=$sum_err"
}
check 1 "$red"
check 4 "$blue"
exit "$status"
