# swayfx-dotfile

Personal SwayFX desktop on Arch Linux for an ASUS laptop
(Ryzen 7 7730U · Vega 8 · 16 GB RAM). Dark-only, near-pure-black palette,
two-bar layout with pinned launchers and an active-windows taskbar.

> **AI agent?** Open [`AGENTS.md`](AGENTS.md) first.
> **Just curious?** Keep reading.

---

## Goals

- Sway's tiling efficiency **plus** conventional desktop ergonomics
  (minimize, maximize, close from a taskbar).
- An opaque pure-black top ribbon (clock, battery, wifi, audio,
  notifications, power) and a floating bottom bar with pinned launchers
  + a `wlr/taskbar` of open windows.
- Dark **only**. Pure black `#000000` background, neutral grays, a small
  accent palette. No Catppuccin.
- Idle RAM under 600 MB (estimated ~560 MB after login, with 40 MB
  headroom kept on purpose so we never sacrifice stability for a few MB).
- Reproducible, staged install — every step validates before the next
  one runs.

## Layout

```
top:    [󰣇]  [1 2 3 …]  ········  [  85%]  [󰕾 60%]  [󰂀 72%]  [󰂚]  [󰐥]
bottom:                       [    ]  [   …running… ]
```

The top bar is an edge-to-edge pure-black ribbon. The bottom bar shows a
pinned-apps group (Ghostty / Brave Origin / Files) and a windows group
containing `wlr/taskbar` icons plus the scratchpad counter when needed.

## Hardware target

| Component | Value                                  |
|-----------|----------------------------------------|
| Laptop    | ASUS                                   |
| CPU       | AMD Ryzen 7 7730U (Zen 3, 8c/16t)      |
| GPU       | iGPU AMD Radeon Vega 8                 |
| RAM       | 16 GB                                  |
| Distro    | Arch Linux (with AUR)                  |
| Session   | Wayland                                |

## Power policy

- AC: ASUS `Balanced` / EPP `BalancePower`, CPU capped at 3.4 GHz.
- Battery: ASUS `Quiet` / EPP `Power`, CPU capped at 2.0 GHz.
- Boost is enabled on AC and disabled on battery; `asusd` limits charging to 92%.
- Low battery: 10% warns and sleeps after a 2-minute countdown, 9–6% notify,
  5% raises an alarm and hibernates. Connecting the charger cancels pending actions.
- Brave Origin and Dev share video flags but have independent preferences.
  In each profile, enable Memory Saver in `brave://settings/performance` and
  disable background apps in `brave://settings/system`. Use `Shift+Esc` to
  sort tasks by CPU and `brave://discards` to inspect inactive tabs.
- `swayfx-browser` loads the local **YouTube Hardware Codecs** extension in
  both profiles at startup. It hides AV1 from YouTube's playback checks on
  Vega 8, leaving VP9, H.264 and audio untouched. Fully quit and reopen each
  browser via the launcher after deployment. In YouTube's **Stats for nerds**,
  check for `vp09` or `avc1` instead of `av01`. An AV1-only quality may be
  unavailable. To revert, remove the `--load-extension` line and restart.
- Vesktop: close to tray to stay connected, or use `Ctrl+Q` in the main
  window or **Quit** from the tray to exit, including during a call.

## How it gets installed

Installation is split into numbered **stages**:

| Stage | What it does                                                |
|------:|-------------------------------------------------------------|
| 00    | Validate/repair Arch minimal premises and power-policy conflicts |
| 01    | zsh + starship + plugins (first, before anything graphical) |
| 02    | Vanilla Sway + AMD drivers + audio + sensors + CPU power caps |
| 03    | Replace Sway with SwayFX from AUR                           |
| 04    | Launcher (fuzzel) + notifications (mako) + XDG portals       |
| 05    | Waybar (one binary, two configs)                             |
| 06    | Clipboard/screenshots, network, Bluetooth, Tailscale, ASUS power |
| 07    | GUI apps (Nautilus, Brave Origin, mpv, GNOME utilities, btop…) |
| 08    | Dark theming for GTK 3/4, Qt, cursor, icons, fonts           |
| 09    | swaylock-effects + wlogout + zram/sysctl tuning              |
| 10    | Apply all dotfiles via `stow -R` (incl. desktop overrides) and run the final checklist |
| 99    | (Optional) graphical login via greetd + ReGreet              |

Optional hardware overlay: the ASUS ELAN `04f3:0c90` fingerprint reader
uses a local `libfprint-elanmoc2-0c90-git` package and per-service PAM
templates for ReGreet and swaylock. See [`.claude/PLAN.md`](.claude/PLAN.md)
under "Optional fingerprint overlay" before enabling it.

Each stage has its own script in `scripts/install/stages/NN-*.sh` and
ends with copy-pasteable validation commands. The master
`scripts/install/run.sh` chains them and stops at the first failure.

> The staged installer and primary Stow configs are implemented. The
> detailed behavioral spec lives in [`.claude/PLAN.md`](.claude/PLAN.md);
> run real stages only on Arch, not from Ubuntu.

### Quick start (once the installer exists)

```bash
# 1. Have Arch minimal already installed (see .claude/STACK.md §1).
#    Stage 00 can repair missing installer-critical packages such as
#    base-devel, starship, stow, jq, less, unzip, zip and p7zip.
# 2. Clone the repo.
git clone https://github.com/<your-user>/swayfx-dotfile.git ~/swayfx-dotfile
cd ~/swayfx-dotfile

# 3. Preview which stages would run.
./scripts/install/run.sh --list

# 4. Dry-run, no writes.
./scripts/install/run.sh --all --dry-run

# 5. Run the full chain (asks for sudo once per stage that needs it).
./scripts/install/run.sh --all

# Resume from a specific stage after fixing a failure:
./scripts/install/run.sh --from 04
```

After the chain completes, log out and log back in on TTY1 — `~/.zprofile`
will start SwayFX automatically.

## Temporary awake mode

Awake starts off in each new session. Run `awake` in a terminal or click the
gray cup to pause idle locking, screen blanking, and suspension. Hover
the amber steaming cup for elapsed time. Click it to stop; Ctrl+C also works in the
launching terminal.
Closing the lid powers off only the internal panel while applications keep
running; opening it restores the panel. External monitors remain available.
The separate `swayidle` listener still locks before sleep and on explicit lock
requests. Start a fresh Sway
session after upgrading from the combined idle/lock configuration.

## Remote OpenCode access

Stage 06 installs Tailscale and keeps `tailscaled.service` enabled. It
deliberately does **not** connect or authenticate the machine. A narrow
operator wrapper works around Tailscale issue #18294: it elevates only the
manually requested first `tailscale up`, or repairs `operator=joel` if the
profile was created with `login`.

OpenCode itself is installed and secured by the separate `opencode-dotfiles`
project. The wrapper reads the fixed loopback
port from the deployed V2 `~/.config/opencode/service.json`. Before connecting,
its health endpoint must return `2xx` without auth or `401` with Basic Auth:

```bash
target="$(tailscale --opencode-url)" && \
  curl --noproxy 127.0.0.1 -s -o /dev/null -w '%{http_code}\n' "$target/global/health"
```

Then one command enables the complete remote surface:

```bash
tailscale up
```

The wrapper connects Tailscale, resets this node's Serve config, proxies
tailnet-only HTTPS root to the configured localhost OpenCode port, and enables
Tailscale SSH. The first invocation may print a browser login URL. It refuses
to publish OpenCode unless the local server is healthy.

Inspect the resulting root URL with `tailscale serve status`. Do not append
`/app` or `/opencode`: OpenCode interprets the first path segment as a Base64
directory identifier, and it also uses absolute `/assets` and `/api` URLs.

One command removes the complete remote surface while leaving the daemon ready:

```bash
tailscale down
```

The wrapper resets Serve, disables Tailscale SSH, and disconnects the node.
Do not configure unrelated Serve routes on this machine: this lifecycle owns
the node's complete Serve configuration.

The default Tailscale policy permits SSH to your own devices. If the tailnet
uses a custom policy, it must grant both network access and Tailscale SSH to
this device; restrict the SSH `users` list to `joel` rather than `root` or all
non-root users.

Never use `tailscale funnel` for OpenCode because Funnel publishes the service
to the public Internet.

On Android:

1. Install the official [Tailscale app](https://tailscale.com/docs/install/android)
   and sign in to the same tailnet.
2. For web access, open the HTTPS hostname printed by
   `tailscale serve status`. If Basic Auth is configured, authenticate as
   `opencode` with the configured password.
3. For the lightest CLI access, install
   [ConnectBot from F-Droid](https://f-droid.org/packages/org.connectbot/)
   and connect to `joel@asus` (or the machine name shown by Tailscale).
   If the client rejects Tailscale SSH's no-password authentication, use the
   username `joel+password` and enter any non-empty password; Tailscale still
   performs the real identity check.
4. Use [Termux from F-Droid](https://f-droid.org/packages/com.termux/) instead
   only if a full local Linux environment is useful. Install its SSH client
   with `pkg install openssh`, then run `ssh joel@asus`.
5. Inside the SSH session, enter the desired project and run `opencode`.
   V2 discovers the shared local service automatically. Check its status
   with `opencode service status`.

## Documentation

| File                                              | What's inside                                        |
|---------------------------------------------------|------------------------------------------------------|
| [`AGENTS.md`](AGENTS.md)                          | Entry point for AI agents                            |
| [`desktop-overrides/README.md`](desktop-overrides/README.md) | `.desktop` overrides — what each file changes and how to add more |
| [`.claude/CONTEXT.md`](.claude/CONTEXT.md)        | Canonical spec — palette, hardware, hard rules       |
| [`.claude/PLAN.md`](.claude/PLAN.md)              | Staged installation plan                             |
| [`.claude/STACK.md`](.claude/STACK.md)            | Package manifest, conflicts, RAM budget              |
| [`.claude/REFERENCES.md`](.claude/REFERENCES.md)  | Upstream research notes                              |

The Spanish-language drafts at the repo root
(`context.claude.md`, `context.codex.md`, `planv2.claude.md`,
`planv2.codex.md`, `StackSwayFx-Arch.md`) are **legacy work-in-progress**.
The English files in `.claude/` supersede them; once the installer is
written and tested, the legacy files will be removed.

## Default keybinds (preview)

| Combo                  | Action                              |
|------------------------|-------------------------------------|
| `Mod+Return`           | Open terminal                       |
| release left `Mod`     | Open/close fuzzel launcher          |
| `Mod+Shift+e`          | Open file manager                   |
| `Mod+q`                | Close window                        |
| `Mod+f`                | Tile/restore previous floating size and position |
| `Mod+Shift+f`          | Toggle fullscreen                   |
| `Mod+w`                | Join/use tabbed workspace layout    |
| `Alt+Tab`              | Toggle with the last-used window in this workspace |
| `Alt+Shift+Tab`        | Cycle workspace windows backwards in creation order |
| `Mod+Tab`              | Return to the previous workspace    |
| `Ctrl+Mod+Left/Right`  | Previous/next workspace             |
| `Mod+m` / `Mod+Shift+m`| Send to / show scratchpad           |
| `Mod+h/j/k/l`          | Move focus                          |
| `Mod+Shift+h/j/k/l`    | Move window                         |
| `Mod+1..9`             | Switch workspace                    |
| `Mod+Shift+1..9`       | Move window to workspace            |
| `Mod+Ctrl+l`           | Lock screen                         |
| `Mod+Ctrl+v`           | Clipboard history (cliphist+fuzzel) |
| `Print` / `Mod+Print`  | Screenshot region / full            |
| `Mod+Shift+Print`      | Screenshot region + crop/edit       |

Both window shortcuts include inactive tabs and floating windows in the current
workspace, excluding hidden scratchpad windows. `Alt+Tab` uses focus history
recorded by the placement daemon in hidden marks that survive reloads;
unrecorded windows fall back to stable creation order. `Alt+Shift+Tab` cycles
backwards in creation order and wraps. Sway exits an obstructing fullscreen
window when focusing another one.

Bottom-bar taskbar clicks: **left** = minimize/restore, **right** =
activate that window, **middle** = close. Use `Mod+f` to maximize.
The global scratchpad counter lists hidden windows on hover. Releasing
the button restores one without hiding a previously restored window.
`Mod+Shift+b` toggles the bottom bar; the choice survives a Sway reload.

Click the clock to toggle the calendar. Escape, an outside click or a
workspace change closes it. Right-click the touchpad indicator to restore
automatic control by the external mouse.

A notification click invokes the application's default action. For passive
notifications with a desktop entry, the helper focuses a matching window
only when unique. Ghostty also gets this fallback after its native surface
action. Critical battery alerts remain visible in Do Not Disturb.

## Ghostty clipboard workaround

Reviewed: 2026-11-12. Ghostty 1.4.0 with GTK 4.24.1 on SwayFX can keep
pasting old text even though `wl-paste` and clipboard history contain the
latest copy. A native clipboard write followed by an application OSC 52
write can trigger this GTK/Wayland ownership bug. See the
[upstream report](https://github.com/ghostty-org/ghostty/discussions/14183)
and [local reproduction notes](.claude/REFERENCES.md#32-ghostty-stale-clipboard-mitigation).

The temporary mitigation in `ghostty/.config/ghostty/config` is:

```ini
clipboard-write = deny
```

It blocks application OSC 52 writes. Ghostty's own `Ctrl+Shift+C/V`,
copy-on-select, and OpenCode's local native clipboard remain available.
Applications that copy **only** through OSC 52, including some SSH, tmux,
and editor setups, cannot copy to the system clipboard with this setting.

### Apply and test

1. Reload Ghostty with **Ctrl+Shift+,**. The deployed config is a Stow
   symlink, so editing the repository file requires no re-stow.
2. In Brave's address bar, type `CLIP-A` without pressing Enter, select it,
   and copy with `Ctrl+C`. Paste into OpenCode with `Ctrl+Shift+V`.
3. Select/copy some text inside OpenCode, then copy `CLIP-B` from Brave.
   Both `Ctrl+Shift+V` and OpenCode's `Ctrl+V` should now paste `CLIP-B`.
   Repeat with different text after using the terminal normally.
4. Check native terminal copying too: hold Shift while dragging over text
   in Ghostty, press `Ctrl+Shift+C`, and paste into Brave with `Ctrl+V`.

Reloading prevents this trigger but may not clear an already-stuck GTK
clipboard. In that case, open a fresh process with
`ghostty --gtk-single-instance=false` and repeat the test there.

### Undo or compare with the previous behavior

- **Permanent rollback:** change the same line to `clipboard-write = allow`
  and reload with **Ctrl+Shift+,**. Removing the line also restores the
  upstream default (`allow`).
- **One-window opt-out:** run
  `ghostty --gtk-single-instance=false --clipboard-write=allow`.
  This tests the previous behavior without editing the saved configuration.
  Close that test window to discard the override.

Keep the mitigation until the sequence above works reliably with `allow`
after an upstream fix. The test window may reproduce the original bug.

## License

Personal dotfiles. Do whatever you want with them; no warranty. If you
borrow ideas, a link back is appreciated but not required.
