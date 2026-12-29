#!/usr/bin/env bash
# Regression tests for the local SwayFX patches, on an isolated headless sway:
# workspace crossfade without wallpaper bleed, the `animation` command, per-kind
# durations, hidden windows that must stay hidden while they animate, and
# window lifecycles that must not crash the compositor.
# Usage: test-patches.sh [sway-binary]     (KEEP=1 keeps the temp directory)
# Exit: 0 = pass, 1 = regression, 2 = the test could not run.
#
# Verified against: sway(5), sway-ipc(7), grim(1)
# Reviewed: 2026-12-28
set -euo pipefail

sway=$(realpath "${1:-/usr/bin/sway}")
tmp=$(mktemp -d "${TMPDIR:-/tmp/opencode}/swayfx-test.XXXXXX")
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
win = Gtk.Window(decorated=False, title=sys.argv[2] if len(sys.argv) > 2 else "window")
win.present()
GLib.MainLoop().run()
EOF

# X11 window that withdraws and maps the same X window again, 30 to 160 ms apart.
cat >"$tmp/xwindow.py" <<'EOF'
import gi
gi.require_version("Gtk", "3.0")
gi.require_version("Gdk", "3.0")
from gi.repository import Gdk, GLib, Gtk
css = Gtk.CssProvider()
css.load_from_data(b"window { background: #ffff00; }")
Gtk.StyleContext.add_provider_for_screen(Gdk.Screen.get_default(), css, 900)
win = Gtk.Window(title="xremap")
win.show_all()
def show(gaps):
    win.show_all()
    GLib.timeout_add(600, cycle, gaps[1:])
def cycle(gaps):
    if gaps:
        win.hide()
        GLib.timeout_add(gaps[0], show, gaps)
GLib.timeout_add(700, cycle, [30, 90, 160])
Gtk.main()
EOF

xwayland=disable
if command -v Xwayland >/dev/null &&
	python3 -c 'import gi; gi.require_version("Gtk", "3.0")' 2>/dev/null; then
	xwayland=enable
fi
cat >"$tmp/config" <<EOF
xwayland $xwayland
output * mode --custom 640x480@60Hz
output * bg #00ff00 solid_color
default_border none
# The gap keeps the wallpaper on screen, so no frame is a direct scan-out of
# a lone window: fades blend the last composited frame and cut without one.
gaps inner 4
animation_duration_ms 250
for_window [title="^float\$"] floating enable, resize set 300 200, move position 40 40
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
alive() { "${clean[@]}" swaymsg -t get_version >/dev/null 2>&1; }
# One pixel as "R G B": pixel [x,y], the center by default.
pixel() {
	"${clean[@]}" WAYLAND_DISPLAY="${display##*/}" grim -t ppm -g "${1:-320,240} 1x1" - |
		tail -c 3 | od -An -tu1 | xargs
}
# wait_window <title>: until a window with that title is mapped.
wait_window() {
	for _ in {1..200}; do
		"${clean[@]}" swaymsg -t get_tree | grep -q "\"name\": \"$1\"" && return 0
		sleep 0.02
	done
	return 1
}
# wait_color <rgb> [x,y]
wait_color() {
	local got=
	for _ in {1..100}; do
		got=$(pixel ${2:-}) || got=
		[[ $got == "$1" ]] && return 0
		sleep 0.1
	done
	echo "expected $1 at ${2:-center}, last pixel: $got" >&2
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

# The `animation` command: accepted forms, and input that must be refused.
grammar=PASS
accept() { "${clean[@]}" swaymsg -q -- "$1" 2>/dev/null || { echo "rejected: $1"; grammar=FAIL status=1; }; }
reject() { if "${clean[@]}" swaymsg -q -- "$1" 2>/dev/null; then echo "accepted: $1"; grammar=FAIL status=1; fi; }
accept 'animation open duration 300 curve 0.05 0.7 0.1 1 scale 0.92'
accept 'animation close scale 0.94 duration 180 curve 0.3 0 1 1'
accept 'animation move duration 280 curve 0.2 0 0 1'
reject 'animation open'
reject 'animation bogus duration 100'
reject 'animation open duration nan'
reject 'animation open duration 5001'
reject 'animation open curve 0.1 0.2 0.3'
reject 'animation open curve 0 0 1 1.5'
reject 'animation move scale 0.9'
reject 'animation open scale 0'
echo "$grammar animation command grammar"

# Per-kind durations: 0 switches at once, a long fade is still blending
# long after the global 250 ms.
switch() {
	local start=${EPOCHREALTIME/[.,]/} r g b
	blended=0 midway=0 reached=0
	msg workspace "$1"
	for _ in {1..300}; do
		read -r r g b <<<"$(pixel)" || blocked "grim failed"
		if [[ "$r $g $b" == "$2" ]]; then reached=1; break; fi
		blended=$((blended + 1))
		if ((r >= 64 && r <= 191 && b >= 64 && b <= 191)); then midway=$((midway + 1)); fi
	done
	elapsed=$(((${EPOCHREALTIME/[.,]/} - start) / 1000))
}
msg 'animation workspace duration 0'
switch 1 "$red"
result=PASS; if ((!reached || blended > 0)); then result=FAIL status=1; fi
echo "$result workspace duration 0: blended samples=$blended"
msg 'animation workspace duration 1500'
switch 4 "$blue"
result=PASS; if ((!reached || elapsed < 900 || elapsed > 3500 || midway < 5)); then result=FAIL status=1; fi
echo "$result workspace duration 1500: target after ${elapsed} ms, midway samples=$midway of $blended"

# Floating window, 300x200 at 40,40 (center 190,140). Hidden while it opens it
# must stay hidden, and closing it while hidden must not flash it. There is no
# crossfade here: every sample is the live scene.
magenta='255 0 255'
# hidden_for <ms>: the window's center shows only wallpaper for that long.
hidden_for() {
	local end=$((${EPOCHREALTIME/[.,]/} + $1 * 1000)) got
	while ((${EPOCHREALTIME/[.,]/} < end)); do
		got=$(pixel 190,140) || blocked "grim failed"
		[[ $got == "$green" ]] || { echo "hidden window drawn: rgb $got"; return 1; }
	done
}
msg 'animation workspace duration 0'
msg 'animation open duration 1000'
msg workspace 7
msg exec "python3 $tmp/window.py '#ff00ff' float"
wait_window float || blocked "floating window not mapped"
msg workspace 8
result=PASS
hidden_for 1300 || result=FAIL status=1
msg workspace 7
# 45,45 lies outside the rectangle the pop-in starts from
if ! wait_color "$magenta" 190,140 || ! wait_color "$magenta" 45,45; then result=FAIL status=1; fi
msg workspace 8
msg '[title="^float$"] kill'
hidden_for 500 || result=FAIL status=1
echo "$result hidden floating window stays hidden while it opens and closes"

# A switched-off kind acts at once: no frame shows the window in between.
# Both points are read from one capture, so they belong to the same frame.
# frame: capture the output. at <x> <y>: that pixel of the capture as "R G B".
frame() {
	"${clean[@]}" WAYLAND_DISPLAY="${display##*/}" grim -t ppm "$tmp/frame.ppm" || blocked "grim failed"
}
at() {
	local header=$(($(stat -c %s "$tmp/frame.ppm") - 640 * 480 * 3))
	od -An -tu1 -j $((header + 3 * ($2 * 640 + $1))) -N 3 "$tmp/frame.ppm" | xargs
}
msg 'animation open duration 0; animation move duration 0; animation close duration 0'
msg workspace 7
msg exec "python3 $tmp/window.py '#ff00ff' float"
result=PASS
for _ in {1..150}; do   # center and the corner outside the pop-in start rectangle
	frame
	[[ $(at 190 140) == "$green" && $(at 45 45) == "$green" ]] || break
done
if [[ $(at 190 140) != "$magenta" || $(at 45 45) != "$magenta" ]]; then
	echo "open: first frame center $(at 190 140), corner $(at 45 45)"; result=FAIL status=1
fi
msg '[title="^float$"] move position 300 250'
frame
if [[ $(at 595 445) != "$magenta" || $(at 45 45) != "$green" ]]; then
	echo "move: first frame new corner $(at 595 445), old corner $(at 45 45)"; result=FAIL status=1
fi
msg '[title="^float$"] kill'
for _ in {1..150}; do
	frame
	[[ $(at 450 350) == "$magenta" && $(at 595 445) == "$magenta" ]] || break
done
if [[ $(at 450 350) != "$green" || $(at 595 445) != "$green" ]]; then
	echo "close: first frame center $(at 450 350), corner $(at 595 445)"; result=FAIL status=1
fi
echo "$result open, move and close with duration 0 act at once"
msg 'animation open duration 250; animation move duration 250; animation close duration 250'

# A view mapped again while its close animation runs (X11 unmap and map)
# used to abort the compositor and lose the window's content. The long close
# outlasts the new container's first transaction, as the abort required.
if [[ $xwayland == enable ]]; then
	yellow='255 255 0'
	msg 'animation close duration 1000'
	msg workspace 6
	msg exec "env GDK_BACKEND=x11 python3 $tmp/xwindow.py"
	wait_window xremap || blocked "X11 window not mapped"
	sleep 3.5 # three unmap/map cycles, then the last long close
	result=PASS
	if ! alive || ! wait_color "$yellow"; then result=FAIL status=1; fi
	echo "$result view mapped again during its close animation"
	alive || exit 1
	msg '[title="^xremap$"] kill'
	msg 'animation close duration 250'
else
	echo "SKIP view mapped again during its close animation (needs Xwayland and GTK 3)"
fi
msg workspace 4
msg 'animation workspace duration 240'

# Lifecycles that used to be fragile: a window closed before it was ever
# shown, and a close animation that runs while the output is powered off.
msg 'assign [title="^hidden$"] workspace 9'
for _ in 1 2; do
	msg exec "python3 $tmp/window.py '#00ffff' hidden"
	sleep 0.7
	msg '[title="^hidden$"] kill'
	sleep 0.4
done
output=$("${clean[@]}" swaymsg -t get_outputs -r | sed -n 's/.*"name": "\([^"]*\)".*/\1/p' | head -n 1)
msg "output $output power off"
msg kill
sleep 0.6
msg "output $output power on"
result=PASS
if ! wait_color "$green" || ! alive; then result=FAIL status=1; fi
echo "$result hidden-window and powered-off closes"
exit "$status"
