# SwayFX 0.6.1 local patches

Optional local build of SwayFX. Stage 03 installs the stock AUR package and
does not apply these patches. The dotfiles work on both builds: stock SwayFX
rejects the `animation` command, the config sends it through `swaymsg -q`, and
every animation then follows `animation_duration_ms`.

## What they change

`workspace-fade.patch`: the stock compositor fades both workspaces
independently, exposing the wallpaper even between two opaque windows. This
patch fades the last composited frame over the new desktop. The outgoing frame
is static, including panels and software cursors. No screenshots are written
to disk. A missing eligible frame results in a cut, not a second per-window
fade.

`animation-engine.patch`, applied on top:

- Animations are sampled once per drawn frame from a monotonic clock, for the
  moment that frame is shown. The stock timer ticked on the refresh period
  truncated to whole milliseconds, so frames repeated or skipped steps and
  animations ended early. A 50 ms timer only steps them while no output
  presents, so a window closed with the panel off is still destroyed.
- `animation open|close|move|workspace [duration <ms>] [curve <x1> <y1> <x2>
  <y2>] [scale <factor>]` tunes each kind, in the config or at runtime.
  Unset values keep the stock behavior: `animation_duration_ms`, ease-out
  cubic (`curve 0.333 1 0.667 1`) and `scale 0.8`. `duration 0` switches one
  kind off and `animation_duration_ms 0` all of them. See `sway(5)` in the
  built package.
- A window whose placement is already queued when it maps (for_window or an
  IPC client such as `swayfx-placement-daemon`) stays hidden until that
  transaction is applied, at most the transaction timeout, and pops in once
  at its final geometry.
- A running animation no longer shows a container that is hidden. Stock
  drew a floating window on the current workspace when it was sent to another
  workspace or the scratchpad while it animated, or closed while hidden.
- A view mapped again while its close animation runs keeps its content and no
  longer aborts the compositor (upstream issue
  [#557](https://github.com/wlrfx/swayfx/issues/557); the fix is upstream PR
  [#620](https://github.com/wlrfx/swayfx/pull/620), still open).
- A frame whose commit fails is tried again every 50 ms, while animations run
  and then 20 more times. With `workspace-fade.patch` alone, a commit that
  fails during a fade is retried at once from inside the repaint, and the
  compositor stops answering until commits work again.

Try values live, then copy them to the `exec_always swaymsg -q 'animation ...'`
line in `sway/.config/sway/config`:

```sh
swaymsg 'animation open duration 300 curve 0.05 0.7 0.1 1 scale 0.92'
```

## Build

Use a **fresh, reviewed** [AUR swayfx](https://aur.archlinux.org/packages/swayfx)
checkout at `0.6.1-2` with its build dependencies installed. Run from this
directory, setting `aur` to the checkout path:

```sh
test "$(sha256sum < "$aur/PKGBUILD" | cut -d' ' -f1)" = 83795ad24abca7c090e73d8a2ec4a52444dfc297585ac68d662b161ac2476fc6 || exit 1
patch -d "$aur" -Np1 < PKGBUILD.patch
cp workspace-fade.patch animation-engine.patch "$aur/"
(cd "$aur" && makepkg)
bash test-patches.sh "$aur/pkg/swayfx/usr/bin/sway"
```

The test needs a render node, GTK 4 with Python GObject bindings, `swaybg`,
`swaymsg` and `grim`; with Xwayland and GTK 3 it also checks the X11 remap.
It runs an isolated headless compositor and checks the crossfade for
wallpaper bleed, the `animation` grammar, that per-kind durations take
effect (including 0), that hidden windows stay hidden while they animate, and
closes of never-shown and powered-off windows. The retry after a failed
commit needs fault injection and is not covered.

Installing the resulting `swayfx` package replaces the system compositor on
the next login. A later AUR upgrade supersedes it: `pacman -Q swayfx` shows
`0.6.1-2.2` while this build is installed. Review and retest before rebasing
onto a new release; reinstall the stock package to revert.
