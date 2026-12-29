# CONTEXT.md — Canonical Project Specification

> **This is the source of truth.** When `PLAN.md`, `STACK.md`, `REFERENCES.md`,
> `AGENTS.md`, `README.md` or any code in this repo contradicts this file,
> **this file wins**. If anything is ambiguous, leave a `TODO:` and explain why
> instead of guessing.
>
> Last reviewed: 2026-12-28.

---

## 1. Who and what

- **User**: Joel.
- **Hardware**: ASUS laptop · AMD Ryzen 7 7730U · iGPU Vega 8 · 16 GB RAM.
- **Distro**: Arch Linux (with AUR).
- **Idle RAM target**: < 600 MB after login, no apps running. The
  estimated baseline (see [STACK §6](STACK.md)) is ~560 MB; the 40 MB
  headroom exists on purpose so that we never trade off
  stability/functionality (the bottom waybar, `nm-applet`,
  `polkit-gnome`) just to shave a few MB.
- **Language policy**:
  - Repository-level docs (this file, `PLAN.md`, `AGENTS.md`, `README.md`,
    code comments, commit messages, scripts) → **English**.
  - User-facing strings inside configs (notification messages, tooltips,
    waybar custom labels) → **Spanish**, except top Waybar tooltips in English.

## 2. First-boot premises (Arch minimal already installed)

This project does **not** install Arch from scratch. It expects a working
Arch system with the items below. The exact `pacstrap` recipe lives in
[STACK.md §1](STACK.md). Stage `00-preflight` validates these, repairs
missing official bootstrap packages when possible, and aborts with a
clear message for non-repairable premises:

- Kernel + firmware: `linux`, `linux-firmware`, `sof-firmware`, `amd-ucode`
  (with bootloader regenerated so `/amd-ucode.img` is loaded before the
  initramfs). Without microcode the 7730U has known instabilities.
- `sudo` installed; user belongs to `wheel`, `video`, `input`, `audio`,
  `storage`, `power`; `%wheel ALL=(ALL:ALL) ALL` uncommented.
- Persistent network from TTY: **`NetworkManager.service` enabled** (or
  `iwd` if the user prefers — but the rest of this plan assumes NM).
- Time: `timedatectl set-timezone <Region/City>` + `systemd-timesyncd`
  active. Without sync, pacman/paru reject signatures.
- Locale: `/etc/locale.gen` with the chosen UTF-8 line uncommented;
  `locale-gen` ran; `/etc/locale.conf` with `LANG=…`.
- TTY: `/etc/vconsole.conf` with `KEYMAP=<layout>` (so TTY is not US QWERTY).
- Pacman: mirrors sorted with `reflector`; `Color`, `ParallelDownloads = 5`
  enabled in `/etc/pacman.conf`; `[multilib]` enabled in case Steam/Wine
  becomes relevant later.
- Tooling pre-installed by `pacstrap` (see STACK.md): `base-devel`, `git`,
  `stow`, `zsh`, `starship`, `nano`/`neovim`, `man-db`, `less`, `curl`/
  `wget`, `openssh`, `lm_sensors`, `jq`, archive
  utilities, hardware diagnostics, EFI tooling, filesystem progs. If a
  package required by the installer itself is missing, stage 00 installs
  it from the official repos with `pacman -S --needed`.

## 3. What "desktop-style SwayFX" means

The user wants Sway's tiling efficiency **without losing the gestures of a
conventional desktop**:

- Floating-window-first workflow for laptop ergonomics; tile/split only
  when explicitly requested.
- Brave Origin opens maximized inside the workspace by default, with the
  top bar visible. Browser F11 is the explicit true-fullscreen path.
- Top bar: clock · battery · wifi · audio · notifications · power button.
- Bottom bar: pinned launchers + active windows (taskbar), visible by
  default and toggled manually when the user wants it hidden.

Mapping to SwayFX features:

| Conventional concept   | Implementation                                               |
|------------------------|--------------------------------------------------------------|
| Minimize               | `scratchpad_minimize enable` + `$mod+m`                      |
| Minimize / restore     | `wlr/taskbar` left click (`minimize-raise`)                  |
| Maximize / restore     | `$mod+f` tiles or restores the previous floating rectangle   |
| Fullscreen             | `$mod+Shift+f` or browser F11                                |
| Window mode            | floating by default; maximize/tile with `$mod+f`              |
| Close from bar         | `wlr/taskbar` middle click                                   |
| Tabbed                 | `$mod+w`; joins the focused window to the workspace tab group |
| Previous window        | `Alt+Tab`; toggle with the last-used window in the current workspace |
| Cycle windows          | `Alt+Shift+Tab`; previous in stable creation order within the current workspace |
| Previous workspace     | `$mod+Tab`; switch back to the previously focused workspace    |
| Tile / split           | automatic Fibonacci splits; `$mod+e` toggles split direction |
| Top bar                | Waybar instance with `top.jsonc` + `top.css`                 |
| Bottom bar             | **Second Waybar instance** with taskbar + scratchpad indicator; manual toggle |

Both window shortcuts include floating windows and inactive tabs, and exclude
hidden scratchpad windows and other workspaces. `Alt+Tab` uses focus history
recorded by the resident placement daemon in hidden per-window marks, which
survive daemon/config reloads. Windows not yet recorded fall back to stable
creation order. `Alt+Shift+Tab` cycles backwards in that creation order and
wraps within the current workspace. Focusing another window follows Sway's
native behavior, including leaving fullscreen when it obscures the target.

`$mod+f`, `$mod+Shift+space`, `$mod+w`, `Alt+Tab` and `Alt+Shift+Tab` are
`bindsym ... nop <action>` bindings. The resident placement daemon answers
them from its binding events in about 2 ms; starting Python for each key
press took about 150 ms. They do nothing while that daemon is down;
`swayfx-daemon-watch` restarts it and `swayfx-maximize` and the daemon's
command-line flags still work without it.

> **Upstream warning about `scratchpad_minimize`**: the SwayFX README says
> "we recommend keeping this setting off, as there are many kinks to iron
> out here." We enable it on purpose — it is the only way to get true
> minimize-from-CSD — but if quirks appear (lost windows, wrong workspace
> on restore), the fallback is: leave it `disable` and accept activation
> without minimize semantics in `wlr/taskbar` and CSD buttons.

## 4. Aesthetic

### 4.1. Palette: pure / near-pure black (NOT Catppuccin)

This **overrides** any older note in this repo or in references that says
Catppuccin. The project uses a neutral very-dark palette:

| Role            | Hex       | Use                                           |
|-----------------|-----------|-----------------------------------------------|
| `--bg`          | `#000000` | bar background, compositor background         |
| `--surface`     | `#0e0e10` | pill background, module background            |
| `--surface-alt` | `#15151a` | hover, scratchpad, secondary panes            |
| `--border`      | `#1f1f24` | subtle pill border, focused window border     |
| `--text`        | `#e6e6e6` | primary text                                  |
| `--text-dim`    | `#9a9aa6` | secondary text, inactive icons                |
| `--accent`      | `#89b4fa` | active workspace, focused border              |
| `--ok`          | `#a6e3a1` | OK states (battery charging)                  |
| `--warn`        | `#f9e2af` | warning                                       |
| `--crit`        | `#f38ba8` | critical (battery < 15 %, urgent windows)     |

> "Near-pure" means the bar background may be `#000000` or `#0a0a0a`.
> The hard rule is **no blue/purple tints** like Catppuccin. Accents may
> reuse Catppuccin hexes, but they must not dominate.
> **Scoped exception:** the top ribbon restores its legacy cool text colors
> (`#cdd6f4`, `#6c7086`, `#45475a`, and `#1e1e2e`) by explicit user choice.
> Its surface remains opaque `#000000`; the compositor and bottom bar keep
> the neutral palette above.

### 4.2. Top bar

- Edge-to-edge 32 px ribbon with an opaque pure-black (`#000000`)
  background; no floating margins or module pills.
- Distro/workspaces/mode stay left, the clock stays centered, and status
  modules stay right.
- Normal icons/text use JetBrainsMono Nerd Font Propo Bold in `#cdd6f4`;
  state warnings keep their semantic colors.
- Active workspace: `--accent` rounded background with `#1e1e2e` text.
- Occupied workspaces use normal text; empty workspaces use `#9a9aa6`
  for contrast. Disabled indicators keep `#6c7086`. Pending notifications
  use the accent color. Volume feedback does not count as pending.
- Separate connectivity, peripherals, system/power and session with thin
  dividers. Keep the speaker fixed in a 14 px slot with four SVG wave
  levels; show the muted icon at zero or when the output is muted.
  Keep battery percentage inline and details in multiline tooltips.
  Use ten horizontal SVG levels driven by native battery states. Overlay a
  bolt only while charging, without moving the percentage or adding a poller.
  Hide Vesktop in the tray. Both network buttons focus or open one NMGUi window.
  The bell dismisses visible notifications, or toggles Do Not Disturb when
  empty or muted. Right-click always toggles Do Not Disturb.
  Use signals for immediate updates and fallback intervals of 15 seconds
  for the bell and 30 seconds for the touchpad.

### 4.3. Bottom bar

- Same pill style; **two centered groups**, do not span full width.
- Group 1 (left): pinned launchers as `custom/*` modules.
- Group 2 (right): `wlr/taskbar` with active windows (icons only,
  `icon-size: 28`) plus the scratchpad counter when needed.
- Initial pinned apps: terminal, browser, files.
- Keep task order stable, highlight the active icon in blue, and hide the
  empty windows pill. Start at 224 px and grow with the contents.
- Click left = minimize/restore; click right = activate the selected
  window (SwayFX ignores the maximize request); click middle = close.
- Hidden scratchpad windows appear as a native global `sway/scratchpad`
  counter. Its tooltip lists their app/title; release restores one hidden
  container without hiding previously restored windows.
- `height: 64`, `margin-bottom: 4px`. `exclusive: false` so floating
  windows can pass underneath.
- `swayfx-waybar-bottom-toggle` manually stops/starts the bottom Waybar
  instance (`$mod+Shift+b`). Reloading Sway preserves that choice.

### 4.4. Blur, opacity, shadows, corners

- **Blur**: Ghostty, Nautilus and GNOME Text Editor in all layouts, plus
  the `wlogout` modal overlay. Other apps stay opaque and unblurred.
- **Opacity**: Sway applies `0.85` to Ghostty and `0.92` to Nautilus and
  GNOME Text Editor, including text and titles. Ghostty stays internally
  opaque so terminal apps with explicit backgrounds get the same effect.
- **Blur cost**: measured on the Vega 8 at 1920x1080 (2026-12-28, on
  battery). Blur adds 1.2 to 2.0 ms of GPU time per frame and a frame takes
  2.2 to 3.9 ms in total, under a quarter of a 60 Hz frame. `blur_passes 2`
  saves at most 0.6 ms and `blur_xray` nothing, so passes 3 / radius 5 stay.
- **Shadows**: disabled globally for GPU/battery savings.
- **Corners**: `corner_radius 14`.
- **Borders**: `default_border pixel 3`, `default_floating_border pixel 3`,
  `smart_borders on`: a lone tiled window loses its border in the same
  transaction as its resize (a daemon `border none` afterwards forced a second
  client resize and stuttered the move animation). A lone floating window
  keeps its 3 px resize border. Only the focused border is painted (yellow);
  unfocused child borders are transparent, so tiled windows sit 10 px apart
  (3 + `gaps inner 4` + 3) and 8 px from the screen edge.
  Clicking the wallpaper leaves the resize border in place but removes the
  yellow focus highlight until a window is focused again.
- **Outer gaps**: 1 px horizontal and vertical when the tiling area is shared.
  Lone tiled or tabbed groups stay flush to the workspace (`smart_gaps on`).
- Per-window blur **disabled** for graphics editors (gimp, krita,
  inkscape, OBS, mpv, virt-manager) so colors are not distorted while
  editing. Pattern from the [vaelixd reference](REFERENCES.md).

### 4.5. Tabbed layout

- Tabs are 28 px high and use `JetBrainsMono Nerd Font Propo Bold 12`.
  `titlebar_padding 4 3` supplies 4 px horizontal and 3 px vertical padding.
- The tab strip/gutter is `#000000`; adjacent 2 px title borders produce
  a 4 px black visual seam. This is a frame, not a real margin.
- Active tab: `#1f1f24` background and `#ffffff` text. Inactive tabs:
  `#0e0e10` background and `#a6a6a6` text. Focus is expressed through
  contrast, not a colored title border. All title colors are opaque.
- Titles are centered. Ghostty and Nautilus use native `<program> - %title`;
  the resident placement daemon removes product-name suffix duplication from
  Brave, VS Code, and GNOME Text Editor. VS Code displays only product and
  project; Sway still ellipsizes any title that exceeds its tab width.
- Tiled content borders stay hidden inside tabbed/stacked groups; the title
  strip already separates each program.
- SwayFX rounds the outer tab group only; it cannot round every tab as an
  independent island without patching the compositor.
- Technical marks start with `_swayfx_` and remain hidden from titles.

## 5. Stack

Full package list lives in [STACK.md](STACK.md). Top-level choices:

- **Compositor**: SwayFX (AUR), 250 ms for window animations and workspace fades.
  The optional local 0.6.1-2.2 build
  ([scripts/install/swayfx-patches](../scripts/install/swayfx-patches/README.md))
  blends the previous composed frame over the new desktop, samples animations
  once per drawn frame and adds the `animation` command. The Sway config tunes
  it to open 350 ms, close 180 ms, move 360 ms and workspace 240 ms; stock
  SwayFX rejects that command and keeps 250 ms for everything.
  New xdg_shell windows float at the default size and first cascade slot
  before their first frame, so they open with a single animation.
  GTK 3 and GTK 4 both use Inter 12.
- **Session start**: TTY1 + `exec sway` in `~/.zprofile`. **No display
  manager** in the main path. Optional Stage 99 sets up `greetd` + ReGreet
  for users who want a graphical login later.
- **Shell**: zsh + starship + plugins (`zsh-completions`,
  `zsh-syntax-highlighting`, `zsh-autosuggestions`). Installed **first**.
- **Terminal**: Ghostty.
- **Terminal font**: FiraCode Nerd Font Mono 14. The Nerd Font variant is
  required so Starship's folder/git icons render correctly. Waybar keeps
  JetBrainsMono Nerd Font for compact status icons. Fuzzel uses
  FiraCode Nerd Font 11 (non-Mono, so icons keep full width).
- **Fallback fonts**: `noto-fonts`, `noto-fonts-cjk`, and `noto-fonts-emoji`
  provide multilingual, CJK, and emoji coverage in stage 08.
- **Launcher**: fuzzel.
- **Notifications**: mako. Use native click actions. For passive alerts
  and after Ghostty's surface action, focus only an unambiguous desktop
  entry match. Only critical battery alerts bypass Do Not Disturb.
- **Bars**: two waybar instances (top: status; bottom: pinned + taskbar).
  Hover and state changes ease colors, borders and opacity over 120 to
  160 ms. Sizes and positions never animate; urgent and critical states
  switch at once.
- **Calendar popup**: `waycal` (AUR), toggled from the clock. Escape,
  outside clicks and workspace/focus changes close the popup and its
  input surface together without adding an application to the taskbar.
- **Window IPC helpers**: `python-i3ipc` for floating placement, stable
  workspace-root tabbing, maximize state, and border policy.
- **Lock**: `swaylock-effects` (AUR).
- **Idle**: `swayidle`. Idle sleep, the lid switch, and both power menus use
  logind's `sleep` action: `suspend-then-hibernate` when hibernation is
  available, plain suspend otherwise.
- **Temporary awake mode**: Off at session start. `awake` or clicking the
  gray cup pauses idle timers and inhibits lid-triggered suspension.
  AC is unlimited. Each battery session allows 4 hours total and at most
  2 cumulative hours with the lid closed. Reopening never resets either
  budget. AC cancels both; unplugging starts fresh. Warn 15 minutes before
  expiry (red cup, explicit renewal). Show elapsed and remaining time on
  hover. Expiry restores idle; also request sleep if still closed on battery.
  An amber steaming cup indicates the active state; click again or press Ctrl+C to
  restore timers. While active, closing the lid powers
  off only active internal panels; opening it powers them back on. Sway switch
  bindings handle this without polling, including while manually locked and
  across config reloads. Exiting `awake` restores panel power and the saved
  idle command. A separate lock listener stays active before sleep and on
  explicit lock requests. External displays and window placement are preserved.
- **Power menu**: `wlogout` uses a 2×2 grid (lock, sleep, reboot, power off).
  The `fuzzel --dmenu` fallback also offers logout.
  The physical power key is handled by Sway (`XF86PowerOff`) and opens this
  menu; logind is configured with `HandlePowerKey=ignore` so it does not
  power off the laptop directly.
- **Wallpaper**: `swaybg`. Pure-black if no image set.
- **Audio**: `pipewire`/`wireplumber`/`pipewire-pulse` + `pavucontrol`.
  Requires `sof-firmware` (premise §2).
- **Network**: NetworkManager. The tray between Wi-Fi and audio shows Blueman's
  native on/off icon and hides the duplicate network indicator. Use
  systemd-resolved for split DNS with Tailscale on this host.
- **Remote access**: Tailscale from the official Arch repository.
  `tailscaled.service` is always enabled, but the installer never connects or
  supplies an auth key. Because Tailscale 1.98.9 cannot persist an operator
  before its first profile login, a wrapper and two exact `sudoers` commands
  bootstrap `tailscale up --operator=joel` or repair a profile created via
  `login` with `tailscale set --operator=joel`. A user-invoked plain `up`
  connects and enables Tailscale SSH. Plain `down` disables SSH and disconnects.
  OpenCode Remote is independent of this lifecycle.
  Other subcommands delegate to the official binary.
- **Bluetooth**: start each Sway session with Bluetooth blocked, even on AC.
  Keep Blueman available for manual activation. Reloads preserve the current state.
- **AMD drivers**: `mesa`, `vulkan-radeon`, `libva-utils`. Arch's
  `mesa` package provides the VA-API Mesa driver on current repos;
  `mesa-vdpau` is no longer available. Requires `amd-ucode`
  (premise §2).
- **Power management**: `asusd` is the sole owner of ASUS platform profiles
  and linked EPP: AC uses `Balanced` / `BalancePower`, battery uses `Quiet` /
  `Power`. A project systemd/udev helper separately owns CPU boost, frequency
  ceilings, USB autosuspend, and Bluetooth: AC uses 3.4 GHz with boost
  enabled; battery uses 2.0 GHz with boost disabled. No TDP tuning is used.
  On AC, refresh a stale nominal ACPI cap only when all Processor cooling
  states are idle. Verify every policy and show effective limits in Waybar.
- **Battery safety**: `asusd` limits charging to 92%. Ignore peripheral
  power supplies. The 5% policy preempts the 10% countdown. Restore only
  the original audio output after an alarm. While discharging,
  `swayfx-battery-alert` (Sway session) shows a critical notification with a
  discreet double bell (`bell.oga`) when the capacity drops to 10%, then sleeps after a 2-minute
  countdown unless the charger is connected. Awake must stop at 10% and
  cannot override the countdown or critical action. Each
  further drop through 6% notifies again (the sound is skipped while locked).
  At 5% the alarm plays twice (at the start and halfway) and the system
  hibernates after a 30 s countdown; waking up at 5% or less gives 60 s with
  the same two alarms. An AC adapter reporting `online=1` cancels any countdown
  within a second. While each alarm clip plays, the output is unmuted and
  speakers are raised to at least 70% (headphones are only unmuted), then the
  previous volume is restored.
  UPower is enabled at boot as the last resort only: it hibernates at 3%
  through a local drop-in, below the session's 5% step, so the two never race
  (they did on 2026-11-09 when both used 5%). If hibernation is unavailable,
  both power off instead.
- **Hibernation**: a 16 GiB `/swapfile` (zram cannot hold a hibernation
  image) plus the mkinitcpio `resume` hook on BusyBox or the native
  hibernate-resume generator and service on systemd initramfs. Stage 09
  validates the selected path without switching initramfs engines.
  The M1502YA opts into a systemd initrd separately via
  `40-swayfx-asus-tpm.conf`. Keep the TPM generator, target and udev ID
  rule together: the stock mkinitcpio 42.2 systemd hook started NvPCR
  setup before udev had processed the TPM on this laptop.
  systemd stores the image location
  in the `HibernateLocation` EFI variable, so no `resume=` kernel parameter
  is needed. A `tmpfiles.d` entry sets the image compressor to LZ4 at boot
  (default LZO): it decompresses much faster, shortening the CPU burst and
  fan noise on hibernate/resume. The image header records the algorithm, so
  restoring never depends on this setting (LZ4 is built into the kernel).
- **Display refresh policy**: `swayfx-refresh-rate` runs inside the Sway
  session and switches only between native modes advertised by the panel.
  Sway reload also runs a delayed one-shot reconciliation because output
  mode can reset without a power-source transition.
  On the ASUS internal panel verified on 2026-05-16, Sway reports
  `1920x1080@60.001Hz` and `1920x1080@48.003Hz`; AC uses ~60 Hz, battery
  uses ~48 Hz. Sunshine mirror holds its chosen native rate across power
  transitions and reloads. Extend leaves the panel on the power profile.
  Do not add forced modelines.
- **Do not use competing generic power policy daemons in the main path**: no
  `power-profiles-daemon`, no `tlp`, no `auto-cpufreq`, no `ryzenadj`.
  Stage 00 detects and removes them only after confirmation or `--yes`.
  The vendor-specific `asusd` daemon is the deliberate exception and owns
  only ASUS profile/EPP selection and the charge threshold.
- **Sensors**: `lm_sensors` + `sensors-detect --auto` so waybar's
  temperature module has data.
- **ASUS-specific**: `asusctl` (AUR) is required for Fn keys, ASUS
  profile/EPP switching, and the 92% battery charge limit.
  `supergfxctl` does not apply (7730U is iGPU-only).
- **Clipboard**: `wl-clipboard` + `cliphist` + `wtype`. Watchers pipe through
  `swayfx-cliphist-store`, which skips text and images marked sensitive
  by `wl-paste` before buffering. Unmarked secrets are not detected.
  It skips text with fewer than 2 non-blank
  characters and browser `<meta http-equiv>` image stubs, and caps history at
  500 items. Ghostty keeps `copy-on-select = clipboard` and herdr keeps its
  defaults. Temporary Ghostty mitigation: `clipboard-write = deny` blocks
  application OSC 52 writes that can leave GTK's Wayland clipboard stuck on
  old text after a competing native write. Ghostty's own copy/paste and
  OpenCode's local native clipboard remain available; OSC-52-only copying
  (including some remote/tmux/editor workflows) is unavailable. Restore
  `clipboard-write = allow` and reload Ghostty to undo this mitigation;
  the README documents verification and an isolated opt-out window.
  `Ctrl+Alt+Shift+V` runs the optional OpenCode ClipHop helper on demand
  in Ghostty. It offers copied PDFs and images on PRIMARY for up to 30 s,
  replacing the middle-click selection without changing Ctrl+C. The helper
  ships with the OpenCode profile; no clipboard watcher is added.
  `swayfx-cliphist-menu` (fuzzel, `$mod+Ctrl+v`) shows pins first
  (`~/.local/share/swayfx-clipboard/pins/`, never trimmed), text and image
  thumbnails, and pastes on Enter via `wtype` (Ctrl+Shift+V for text in
  Ghostty, Ctrl+V elsewhere). Alt+1 pins/unpins, Alt+2 deletes, Alt+3 names
  a pin (stored in the file name: `<timestamp>__<name>.<ext>`), Alt+0 wipes
  history after confirmation and keeps pins.
  `swayfx-cliphist-menu images` (`$mod+Ctrl+Shift+v`) lists only images as
  two large unlabeled previews per page.
- **Text editor launch**: `swayfx-text-editor` (launcher + `$mod+Shift+t`).
  No window: plain launch so the saved session (tabs + drafts) is restored.
  Window exists: focus it, then Ctrl+T for a blank tab; the key is sent only
  after Sway reports the editor focused. Never use `--new-window`: it skips
  session restore.
- **Markdown preview**: `glow` in Ghostty via the `Vista previa Markdown`
  desktop entry (Open With for `.md`). It does not render Mermaid diagrams or
  images; use a Brave Markdown extension for those.
- **Screenshots**: `grim` + `slurp` + `satty` (official repo).
- **Brightness**: `brightnessctl`.
- **Blue-light filter**: `gammastep`.
- **File manager**: Nautilus (preferred per user's stack note). Thunar is
  a lighter alternative if RAM is tight.
- **Optional Nextcloud desktop client**: launch on demand only. A user D-Bus
  service override rejects passive activation by Nautilus/CloudProviders so
  opening Files cannot start Nextcloud and request the keyring password. Keep
  its normal launcher and integration while running; leave session autostart
  disabled. Fingerprint login does not unlock the encrypted keyring: its first
  deliberate use by an application may prompt once per session.
- **Login keyring**: this laptop uses password login in ReGreet so
  `pam_gnome_keyring.so` can unlock the encrypted `login` keyring with the
  account password. Fingerprint remains available in swaylock. Both GNOME
  Keyring D-Bus activation names delegate to the existing systemd user service
  to avoid duplicate daemons. Existing keyrings must be backed up and migrated
  without deleting their contents; the keyring and account passwords must match.
- **Browser**: `brave-origin-bin` (AUR on Arch, per Brave's upstream Linux
  installer) launched through `swayfx-browser` with Wayland + VAAPI flags.
  Both launch modes share video acceleration flags. The package wrapper reads
  `brave-origin-flags.conf` for ANGLE, Vulkan and keyring options. The Dev
  profile keeps its own data directory and security flags. Use native Memory
  Saver and disable background apps in each profile; do not kill media tabs.
  On Vega 8, the launcher loads a local YouTube-only codec preference in
  both profiles: keep VP9/H.264 available and avoid software AV1 playback.
- **Editor**: `gnome-text-editor`.
- **PDF**: `papers`.
- **Office suite**: `onlyoffice-bin` (AUR), shown as `Office` in fuzzel and
  default for OOXML, ODF, legacy MS Office, RTF and CSV files. It is X11-only
  (XWayland): Sway exports `DISPLAY` to the D-Bus/systemd environment so
  Nautilus can launch it. The desktop override passes `--system-title-bar` so
  Sway's border wraps the window instead of ONLYOFFICE's shadowed custom frame.
- **Images**: `loupe`.
- **Calculator**: `gnome-calculator` (floating).
- **Multimedia**: `mpv` with its built-in OSC and `hwdec=auto-safe`.
- **Browser storage**: use GNOME Libsecret with the unlocked login keyring.
- **Terminal I/O**: use Ghostty's epoll backend to avoid io_uring wait accounting.
- **Archive backends**: `unzip`, `zip`, `p7zip`, `tar`, `file-roller`,
  `thunar-archive-plugin` (used regardless of Nautilus vs Thunar).
- **Resource monitors**: `mission-center` (official repo, GUI), `btop` (TUI).
- **Diagram CLI**: `mermaid-cli` provides `mmdc` for rendering Mermaid
  diagrams on demand; it does not run in the desktop session.
- **Custom-module helper**: `jq`.
- **Terminal pager**: `less`, installed in stage 00 so `git`, GitHub CLI
  workflows, and `man` pages have a reliable pager on minimal installs.
- **Firewall (optional)**: `ufw`. Installed **inactive**; user enables it
  after setting their own rules.
- **zram**: `zram-generator`, half of RAM capped at 8 GiB, zstd, priority 100, with
  `vm.swappiness=180` and `vm.page-cluster=0` for compressed-RAM swap
  under Docker/container pressure. The hibernation `/swapfile` keeps the
  kernel default lower priority, so zram stays the primary swap.
- **Fingerprint reader (optional, experimental)**: the ASUS internal
  reader is `04f3:0c90 ELAN:ARM-M4`. It is not handled by Arch's
  official `libfprint` package at the time of this review. The working
  local path uses `fprintd` plus a custom Arch package,
  `libfprint-elanmoc2-0c90-git`, built from Davide Depau's `elanmoc2`
  branch at commit `11f0316`. Do not enable fingerprint auth globally in
  `/etc/pam.d/system-auth`; use the optional per-service templates
  `system/pam.d/greetd-fingerprint` and
  `system/pam.d/swaylock-fingerprint` after enrollment verifies with
  `fprintd-verify`.

- **Optional Moonlight host**: `swayfx-sunshine` runs the pinned Sunshine
  AppImage on demand, outside the installer. Mirror the focused output or
  extend to a temporary headless output. Use wlroots capture, VA-API, local
  audio by default with per-app routing to Sunshine via PipeWire, keyboard
  and mouse, one LAN or Tailscale peer, and a dedicated
  service-only uinput group. Fuzzel selects the mode, a quality preset
  (48 Hz saver or 75 Hz fluid, 60 Hz fluid on the physical panel, default
  by supply) and an editable per-IP profile (name, keyboard and quality).
  Profiles never grant or revoke access. When stopped, Fuzzel separately
  lists Sunshine pairings and confirms revocation by UUID. Keep pairings
  across boots; recover duplicate certificates offline, never during a stream.
  Only Sunshine's virtual keyboard follows the profile, including live changes.
  A signal-driven top bar cast icon shows waiting/connected state;
  clicking offers cancel (default), switch mirror/extend, edit keyboard or stop.
  Reserve the named headless output disabled while waiting; only enable it
  on Desktop preparation at Moonlight's requested resolution. Release it on exit.
  Keep the selected local sink after Sunshine starts capture. Volume keys
  show the target device and level in one replaceable notice; Waybar names it.
  Extended Desktop follows Moonlight's requested resolution and bitrate.
  A switch restarts Sunshine inside the same unit: no new authorization or
  IP, but Moonlight must reopen Desktop. No idle polling.
- **Optional Moonlight client**: `moonlight-qt` from `extra`, installed manually,
  only running while its window is open.

## 6. Implementation philosophy

### 6.1. Stage by stage, small to big

Installation is split into numbered **stages**. Each stage:

1. Does **one cohesive thing** (one cluster of packages or configs).
2. Validates at the end with copy-pasteable commands.
3. **Stops the chain** if validation fails.
4. Is **idempotent**: running it twice does not break anything (relies on
   `--needed`, `stow -R`, `mkdir -p`, presence checks).

### 6.2. Master script + per-stage scripts

```
scripts/install/
├── run.sh              # master entrypoint
├── lib/
│   ├── common.sh       # logging, helpers (info, warn, die, run, confirm)
│   ├── pkg.sh          # paru/yay/pacman wrappers
│   └── checks.sh       # post-stage validation helpers
└── stages/
    ├── 00-preflight.sh         # validate/repair Arch minimal premises
    ├── 01-shell.sh             # zsh + starship + plugins (FIRST)
    ├── 02-base.sh              # sway + drivers + audio + sensors + cpupower
    ├── 03-swayfx.sh            # replace sway with SwayFX (AUR)
    ├── 04-session.sh           # fuzzel + mako + xdg portals + polkit
    ├── 05-bars.sh              # waybar (two instances)
    ├── 06-utils.sh             # clipboard, screenshots, NM/BT, Tailscale, ASUS power
    ├── 07-apps.sh              # GUI apps + TUI utilities + archive backends
    ├── 08-theming.sh           # GTK/Qt dark, fonts, cursor, icons
    ├── 09-lock-power.sh        # swaylock-effects, wlogout, UPower, zram, hibernation
    └── 10-final.sh             # stow everything + run final checklist
```

Optional stage (do **not** include in `--all`):

- `99-greetd.sh` — graphical login via greetd + ReGreet + cage. Run
  manually only after the rest is stable. Installs a greetd PAM policy
  without `pam_securetty`, because ReGreet does not provide a classic
  PAM_TTY item and can otherwise fail with `SERVICE_ERR`.
- Fingerprint PAM templates are optional overlays, not stages:
  `system/pam.d/greetd-fingerprint` and
  `system/pam.d/swaylock-fingerprint`. They place `pam_fprintd.so`
  before password auth for only those two services.

CLI:

```
./scripts/install/run.sh [--all] [--from NN] [--only NN] [--list]
                         [--dry-run] [--yes]
```

- `--list` prints the stages and exits.
- `--from 04` resumes from stage 04.
- `--only 03` runs only stage 03.
- `--all` runs every stage in order (the default if no flag given is
  prompt-then-`--all`).
- `--dry-run` propagates `DRY_RUN=1` to every stage; nothing is written.
- `--yes` skips the initial confirmation prompt.

### 6.3. Script contract

- All scripts start with `set -euo pipefail` and `IFS=$'\n\t'`.
- All scripts source `lib/common.sh` for logging.
- Logs append to `~/swayfx-dotfiles-install.log`.
- Per-stage state in `~/.local/state/swayfx-dotfiles/stages/<NN>.done`.
- Backups of pre-existing files in
  `~/.local/share/swayfx-dotfiles/backups/<timestamp>/`.
- A failing stage exits non-zero; the master aborts the chain.
- No `sudo` mid-script. Each stage that needs root runs `sudo -v` at the
  very top and refreshes the timestamp; the user enters the password once.
- No `cp` for dotfiles inside scripts; **always** `stow -R`.
- No destructive ops (`rm -rf`, `pacman -R --no-confirm`) without explicit
  user confirmation flag.

### 6.4. Dotfile application: GNU Stow

- The repo is structured as Stow packages (`sway/`, `waybar/`,
  `ghostty/`, `fuzzel/`, `mako/`, `swaylock/`, `wlogout/`, `gtk/`,
  `environment/`, `gammastep/`, `mpv/`, `colors/`, `starship/`,
  `zsh/`, `scripts/`).
- The repo includes a `.stow-local-ignore` so Stow does not symlink
  `*.md`, `.git`, `.claude`, `system/`, `scripts/install/`, `old/`.
- `10-final.sh` runs `stow -R --target "$HOME" <pkg>` for each existing
  package, skipping empty placeholders.
- A `--simulate` pass first detects conflicts and writes them to the log;
  conflicting files are backed up before `stow` overwrites the path.

### 6.5. When a stage fails

- Do **not** patch the next stage; fix the failing one.
- Read the last `[ERROR]`/`[FATAL]` line in
  `~/swayfx-dotfiles-install.log`.
- Resume with `./scripts/install/run.sh --from NN`.

## 7. Repo layout (target)

```
swayfx-dotfile/
├── README.md                        # English, user-facing
├── AGENTS.md                        # English, agent entry point
├── .gitignore
├── .stow-local-ignore
├── .claude/
│   ├── CONTEXT.md                   # this file (English, canonical)
│   ├── PLAN.md                      # staged plan (English)
│   ├── STACK.md                     # package list / tool choices
│   ├── REFERENCES.md                # reference repo analysis + SwayFX upstream
│   └── settings.local.json
├── scripts/
│   ├── install/
│   │   ├── run.sh
│   │   ├── lib/{common,pkg,checks}.sh
│   │   └── stages/{00..10}-*.sh
│   └── .local/bin/                  # powermenu, screenshot, waybar helpers
├── sway/.config/sway/config
├── waybar/.config/waybar/{top,bottom}.{jsonc,css}
├── ghostty/.config/ghostty/config
├── fuzzel/.config/fuzzel/fuzzel.ini
├── mako/.config/mako/config
├── swaylock/.config/swaylock/config
├── wlogout/.config/wlogout/{layout,style.css}
├── gtk/.config/{gtk-3.0,gtk-4.0}/{settings.ini,gtk.css}
├── environment/.config/environment.d/sway.conf
├── gammastep/.config/gammastep/config.ini
├── mpv/.config/mpv/mpv.conf
├── scripts/.local/bin/swayfx-browser
├── colors/.config/colors/blacked.conf
├── starship/.config/starship.toml
├── zsh/{.zshrc,.zprofile,.zshenv}
├── system/                          # /etc + /usr/local system templates
└── (legacy files: PLAN.codex.md, planv2.codex.md, etc. — to be removed)
```

## 8. Naming conventions

- Shell variables: `UPPER_SNAKE`.
- Bash functions: `verb_object`, `snake_case`.
- Stage files: `NN-short-name.sh` (NN = two digits, leading zero).
- Section headers in configs: `# ──── Section ────`.
- Verification line at the top of every config:
  `# Verified against: <upstream URL> · Reviewed: YYYY-MM-DD`.

## 9. Hard rules ("don't do this")

- **Do not** mix Catppuccin surfaces into the bars or compositor. The only
  exception is the explicit legacy top-ribbon text set in §4.1; its surface
  remains pure black.
- **Do not** use `nwg-dock` for the bottom bar. Use a second waybar
  instance with pinned `custom/*` + `wlr/taskbar`.
- **Do not** drop terminal opacity below `0.85`.
- **Do not** install `swaylock` (official) alongside `swaylock-effects`
  (AUR) — they conflict. Stick to `swaylock-effects`.
- **Do not** enable shadows globally or per-window; they stay disabled for
  GPU/battery savings.
- **Do not** install `power-profiles-daemon`, `tlp` or `auto-cpufreq`
  in the main path. Stage 00 removes them when confirmed. CPU ceilings,
  boost, USB autosuspend, and Bluetooth are handled by the project helper;
  ASUS profiles/EPP and charge protection are handled only by `asusd`.
- **Do not** install `ryzenadj` in the main path. Stage 00 removes it
  when confirmed. CPU frequency ceilings use `cpupower`; RyzenAdj is only
  for explicit low-level TDP experiments.
- **Do not** auto-enable `ufw`. Install it disabled; user enables it
  after defining their own ruleset.
- **Do not** connect Tailscale during installation, automate login/auth keys,
  or run the wrapper on boot. The wrapper may orchestrate SSH only after
  a user explicitly invokes plain `up` or `down`, and
  may elevate only the exact operator bootstrap/repair commands.
- **Do not** depend on OpenCode or change Serve routes during `up` or `down`.
- **Do not** copy configs with `cp` from the install scripts. Always
  `stow -R`.
- **Do not** advance past a stage whose validation failed.
- **Do not** skip stage `00-preflight`. Stages 01+ assume premises §2.
- **Do not** hardcode output names (`eDP-1`, `HDMI-A-1`); use `output *`
  and document how to query with `swaymsg -t get_outputs`.
- **Do not** hardcode battery names (`BAT0`/`BAT1`) without a comment
  pointing to `/sys/class/power_supply` for adjustment.
- **Do not** introduce a display manager in the main path. greetd is
  optional.
- **Do not** enable fingerprint auth in global PAM files like
  `/etc/pam.d/system-auth` or `/etc/pam.d/system-login`. Keep it scoped
  to ReGreet and swaylock unless the user explicitly accepts the wider
  blast radius.
- **Do not** apply blur or opacity to layer-shell surfaces (waybar, mako,
  swaybg). They stay opaque/transparent as configured by their own CSS.
  The only exception is the documented `wlogout` modal overlay blur.
- **Do** annotate every deviation from upstream with `# DEVIATION:`
  followed by the rationale.

## 10. Acceptance checklist (final, after `10-final.sh`)

Grouped so a failure points to the responsible stage.

### 10.1. Premises (§2 / stage 00)

- [ ] `pacman -Q amd-ucode sof-firmware sudo` → all installed.
- [ ] `pacman -Q starship stow jq less unzip zip p7zip` → all installed.
- [ ] `command -v makepkg make gcc fakeroot pkgconf` → base-devel
      toolchain available.
- [ ] `for p in power-profiles-daemon tlp auto-cpufreq ryzenadj; do pacman -Q "$p" && exit 1; done` → no rejected power policy package installed.
- [ ] `systemctl is-active NetworkManager` → `active`.
- [ ] `systemctl is-active systemd-timesyncd` → `active`.
- [ ] `localectl status | grep "System Locale"` → expected `LANG=`.
- [ ] `cat /proc/cmdline` shows `amd-ucode.img` (or equivalent).

### 10.2. Session and compositor (stages 01–05)

- [ ] Logging in on TTY1 starts SwayFX automatically via `~/.zprofile`.
- [ ] `swaymsg -t get_version` responds and `sway --version | grep -i swayfx`
      (or `pacman -Q swayfx`) confirms the SwayFX provider.
- [ ] `pgrep -a waybar | wc -l` → 2.
- [ ] Top bar visible as an opaque pure-black 32 px ribbon.
- [ ] Bottom bar visible on the desktop: pinned apps + active windows.
- [ ] Minimizing a window hides its task icon and shows/increments the
      scratchpad indicator; tooltip lists it and clicking restores/cycles it.
- [ ] `$mod+Shift+b` toggles the bottom bar between visible and hidden.
- [ ] Pinned apps launch terminal, browser, files.
- [ ] Left click on taskbar minimizes/restores; right activates;
      middle closes.
- [ ] Normal windows cascade by workspace. Native dialogs keep their size;
      Brave Origin opens maximized below the top bar except for dialogs and PiP.
- [ ] `$mod+Shift+f` toggles fullscreen; `$mod+f` maximizes/restores and
      `$mod+w` creates a stable 28 px tabbed group without a workspace flash.
- [ ] `Alt+Tab` toggles with the last-used current-workspace window;
      `Alt+Shift+Tab` cycles backwards through current-workspace windows in
      stable creation order, including inactive tabs and floating windows.
      Neither shortcut restores hidden scratchpad windows or leaves the
      workspace; `$mod+Tab` still switches to the previous workspace.
- [ ] Blur survives maximize, restore and tabbing: Ghostty windows at
      0.85, Nautilus and GNOME Text Editor at 0.92.

### 10.3. Hardware and services (stages 02 / 06 / 09)

- [ ] `vainfo` reports `VAEntrypointVLD` for H264 and HEVC.
- [ ] `wpctl status` lists sink and source.
- [ ] `sensors` reports CPU temperature (lm_sensors configured).
- [ ] `systemctl is-enabled swayfx-cpu-frequency-limit` → `enabled`.
- [ ] On battery, CPU `scaling_max_freq` is exactly `2000000` and boost is
      `0`; on AC, the ceiling is exactly `3400000` and boost is `1`.
- [ ] `asusd.service` is active; `asusctl profile get` reports AC
      `Balanced` and battery `Quiet`; active EPP is `balance_power` on AC or
      `power` on battery. Automatic source switching and linked EPP mappings
      are enabled.
- [ ] Every battery `charge_control_end_threshold` is `92`.
- [ ] `/etc/UPower/UPower.conf.d/50-swayfx-battery.conf` sets
      `PercentageAction=3.0` and `CriticalPowerAction=Hibernate`;
      `systemctl is-enabled upower` → `enabled`.
- [ ] `swapon --show` lists `/swapfile`; logind `CanHibernate` reports `yes`;
      `systemctl hibernate` restores the session after power-on.
- [ ] `/etc/systemd/logind.conf.d/20-swayfx-lid-sleep.conf` sets
      `HandleLidSwitch=sleep`.
- [ ] Awake resets on AC, warns at 15 minutes remaining, renews on right-click
      with the lid open, and expires after 4 hours on battery or 2 hours
      cumulatively closed. Closed-lid expiry also requests sleep.
- [ ] While discharging, 10% stops Awake and shows a 2-minute countdown before sleep, each
      drop through 6% notifies, and 5% raises an alarm before hibernating;
      connecting the charger cancels the pending action.
- [ ] `swaymsg -t get_outputs` shows the internal panel at ~60 Hz on AC
      and ~48 Hz on battery, using modes listed under that output.
- [ ] `notify-send "test" "ok"` displays a notification.
- [ ] `brightnessctl set +5%` changes brightness.
- [ ] `nmcli device status` lists wifi; the top bar reflects it.
- [ ] `bluetoothctl show` reports the controller.
- [ ] `pacman -Q tailscale` succeeds and `tailscaled.service` is enabled
      and active even while disconnected.
- [ ] The exact operator-bootstrap `sudoers` policy and `~/.local/bin/tailscale`
      wrapper are installed. Before login, `BackendState` may be `NeedsLogin`;
      after wrapper login, `tailscale debug prefs | jq -r .OperatorUser`
      prints `joel`.
- [ ] Tailscale SSH works without OpenCode; after plain `down`, SSH is
      disabled and `WantRunning` is false.
- [ ] `swaylock -f` locks with blur over the screenshot.
- [ ] `wlogout` opens the power menu.
- [ ] Pressing the physical power button opens the power menu instead of
      powering off directly.
- [ ] Optional fingerprint path: `fprintd-verify -f right-index-finger
      "$USER"` succeeds before installing the fingerprint PAM overlays.
      If enabled, ReGreet and swaylock try fingerprint first and fall
      back to password after the configured timeout.

### 10.4. Theming and shell (stages 01 / 08)

- [ ] `gsettings get org.gnome.desktop.interface color-scheme` →
      `'prefer-dark'`.
- [ ] `getent passwd $USER | grep -q '/zsh$'` → zsh is the login shell.
- [ ] Starship prompt visible in zsh (e.g. `›` arrow).
- [ ] zsh autosuggestions and syntax-highlighting active.
- [ ] `fc-match 'FiraCode Nerd Font'`, `fc-match 'JetBrainsMono Nerd Font'`,
      and `fc-match 'Inter'` → fonts registered.
- [ ] `pacman -Q noto-fonts noto-fonts-cjk noto-fonts-emoji` → all installed.

### 10.5. Resources (stage 09 / 10)

- [ ] `free -m` 30 s after login with no apps → < 600 MB used (target
      ~560 MB; ceiling 600 MB).
- [ ] `zramctl` shows `/dev/zram0` at half RAM (up to 8 GiB), zstd.
- [ ] `sysctl -n vm.swappiness` → `180`.
- [ ] `sysctl -n vm.page-cluster` → `0`.
- [ ] `~/swayfx-dotfiles-install.log` has no `[ERROR]` / `[FATAL]` lines.

- [ ] Optional Sunshine: verify both displays, local and remote input,
  disconnect cleanup and no user access to `/dev/uinput` outside the unit.

## 11. Glossary

- **Stage**: one numbered script that performs a slice of the install and
  validates the result.
- **Pill**: a waybar module group with padding, background, border and
  border-radius that produces the visual reference design.
- **CSD** (Client-Side Decorations): the app draws its own
  close/maximize/minimize buttons; the alternative is SSD where the
  compositor draws them. SwayFX honors CSD.
- **wlr/taskbar**: waybar module that lists open toplevels via the
  `wlr-foreign-toplevel-management-unstable-v1` protocol.
- **scratchpad_minimize**: SwayFX setting that makes minimize requests
  (CSD button or IPC) move the window to the scratchpad. Marked
  experimental upstream; we enable it deliberately.
- **layer_effects**: SwayFX directive that applies blur/shadows/corner
  radius to layer-shell namespaces (e.g. waybar). We do **not** use blur
  here, but the directive is documented in case the user wants to enable
  it on swaylock or mako selectively.
