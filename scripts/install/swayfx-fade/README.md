# SwayFX 0.6.1 workspace fade

The stock compositor fades both workspaces independently, exposing the
wallpaper even between two opaque windows. This patch fades the last
composited frame over the new desktop. It uses the existing duration and
curve. The outgoing frame is static, including panels and software cursors.
No screenshots are written to disk. A missing eligible frame results in a
cut, not a second per-window fade.

Build in a **fresh, reviewed** [AUR swayfx](https://aur.archlinux.org/packages/swayfx)
checkout at `0.6.1-2` with its build dependencies installed. Run from this
directory, setting `aur` to the checkout path:

```sh
test "$(sha256sum < "$aur/PKGBUILD" | cut -d' ' -f1)" = 83795ad24abca7c090e73d8a2ec4a52444dfc297585ac68d662b161ac2476fc6 || exit 1
patch -d "$aur" -Np1 < PKGBUILD.patch
cp workspace-fade.patch "$aur/"
(cd "$aur" && makepkg)
bash test-fade.sh "$aur/pkg/swayfx/usr/bin/sway"
```

The test needs a render node, GTK 4 with Python GObject bindings, `swaybg`,
`swaymsg` and `grim`. It runs an isolated headless compositor and checks for
intermediate red/blue frames with no added green from the wallpaper.

Installing the resulting `swayfx` package replaces the system compositor
on the next login. A later AUR upgrade may supersede it. Review and retest
before rebasing; reinstall the stock package to revert.
