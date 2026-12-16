# STACK.md — Package Manifest and Tool Choices

> Derived from [CONTEXT.md §5](CONTEXT.md). When a package decision
> changes, update CONTEXT first, then mirror it here. Stages in
> [PLAN.md](PLAN.md) install from these lists.
>
> Last reviewed: 2026-11-07.

---

## 1. Pre-repo: Arch minimal `pacstrap`

This is the baseline the user installs from the Arch ISO **before**
cloning this repo. It satisfies all premises in CONTEXT §2.

```bash
pacstrap -K /mnt \
  base linux linux-firmware sof-firmware amd-ucode \
  networkmanager sudo git base-devel \
  zsh starship stow \
  lm_sensors jq \
  nano man-db man-pages less texinfo \
  efibootmgr dosfstools \
  btrfs-progs exfatprogs ntfs-3g \
  pciutils usbutils lshw hwinfo inxi \
  reflector pacman-contrib openssh \
  curl wget rsync unzip zip p7zip
```

Stage 00 can repair missing official packages from this installer-critical
set (`base-devel`, `git`, `zsh`, `starship`, `stow`, `lm_sensors`, `jq`,
`less`, `curl`, `wget`, `openssh`, `unzip`, `zip`, `p7zip`, plus firmware and
NetworkManager). It still assumes a booted Arch system, a non-root target
user with working `sudo`, usable pacman repos, and network connectivity.

After `arch-chroot /mnt`:

```bash
ln -sf /usr/share/zoneinfo/<Region>/<City> /etc/localtime
hwclock --systohc
# Edit /etc/locale.gen, run: locale-gen
# Edit /etc/locale.conf, /etc/hostname, /etc/hosts
# Edit /etc/vconsole.conf (KEYMAP=...)
useradd -m -G wheel,video,input,audio,storage,power joel
passwd joel
EDITOR=nano visudo                # uncomment %wheel ALL=(ALL:ALL) ALL
systemctl enable NetworkManager.service systemd-timesyncd.service
# Install bootloader (systemd-boot or GRUB) — see ArchWiki
# IMPORTANT: ensure amd-ucode.img is loaded BEFORE initramfs in the
#            bootloader entry, e.g.:
#              initrd /amd-ucode.img
#              initrd /initramfs-linux.img
```

---

## 2. Per stage — what each script installs

The full per-stage breakdown lives in [PLAN.md §2](PLAN.md). This is the
flat manifest grouped by repo source for review.

### 2.1. Official repos (`pacman -S --needed`)

#### Stage 00 — preflight repair
```
linux-firmware sof-firmware amd-ucode
networkmanager git base-devel
zsh starship stow
lm_sensors jq less curl wget openssh
unzip zip p7zip
```

#### Stage 01 — shell
```
zsh starship
zsh-completions zsh-syntax-highlighting zsh-autosuggestions
ttf-firacode-nerd ttf-jetbrains-mono-nerd inter-font
```

#### Stage 02 — base
```
sway swaybg ghostty
mesa vulkan-radeon libva-utils
pipewire wireplumber pipewire-pulse pipewire-jack
sof-firmware alsa-ucm-conf
xorg-xwayland qt5-wayland qt6-wayland
xdg-utils xdg-user-dirs polkit polkit-gnome
lm_sensors cpupower
```

#### Stage 04 — session
```
fuzzel mako
python-i3ipc
xdg-desktop-portal xdg-desktop-portal-wlr xdg-desktop-portal-gtk
```

#### Stage 05 — bars
```
waybar otf-font-awesome
```

#### Stage 06 — utils
```
wl-clipboard cliphist wtype glow
grim slurp satty
brightnessctl gammastep
wdisplays pavucontrol playerctl
networkmanager network-manager-applet
bluez bluez-utils blueman
swayidle libnotify
jq ufw tailscale
```

System integration installed by stage 06 and Stow stage 10:

```
/etc/sudoers.d/90-tailscale-operator  # exact operator bootstrap commands
~/.local/bin/tailscale                # delegates to /usr/bin/tailscale
```

#### Stage 07 — apps
```
nautilus loupe papers gnome-text-editor gnome-calculator
file-roller mpv
mission-center btop tree htop
unzip zip p7zip tar
mermaid-cli
```

> Lighter alternative for stage 07 if RAM is tight: replace `nautilus`
> with `thunar gvfs tumbler thunar-volman thunar-archive-plugin`.

#### Stage 08 — theming
```
adw-gtk-theme papirus-icon-theme
qt6ct kvantum nwg-look
ttf-firacode-nerd ttf-jetbrains-mono-nerd noto-fonts noto-fonts-cjk noto-fonts-emoji inter-font
```

Noto supplies multilingual, CJK, and emoji fallback fonts without a resident daemon.

#### Stage 09 — lock & power
```
zram-generator
```

System tuning installed by the stage:

```
/etc/systemd/zram-generator.conf       # half RAM, 8 GiB cap, zstd, priority 100
/etc/sysctl.d/99-swayfx-zram.conf      # swappiness=180, page-cluster=0
/etc/systemd/logind.conf.d/10-swayfx-power-key.conf
                                      # physical power key handled by Sway
/etc/systemd/logind.conf.d/20-swayfx-lid-sleep.conf
                                      # lid uses the sleep action (s2h)
/etc/UPower/UPower.conf.d/50-swayfx-battery.conf
                                      # last-resort hibernate at 3%; upower
                                      # enabled at boot
/etc/mkinitcpio.conf.d/50-swayfx-resume.conf
                                      # resume hook for hibernation
/etc/tmpfiles.d/50-swayfx-hibernate.conf
                                      # LZ4 hibernation image compression
/swapfile                             # 16 GiB hibernation target
```

#### Stage 99 — greetd (optional)
```
greetd greetd-regreet cage
```

### 2.2. AUR (`paru -S --needed`)

#### Stage 00 — preflight bootstrap
```
paru                  # AUR helper itself, only if not present
```

#### Stage 03 — SwayFX
```
swayfx
```

#### Stage 05 — bars
```
waycal                # top-clock calendar popup
```

#### Stage 06 — utils
```
asusctl               # ASUS Fn keys, profile/EPP policy, 92% charge limit
```

#### Stage 07 — apps
```
brave-origin-bin
onlyoffice-bin        # office suite, on demand only
```

#### Stage 08 — theming
```
# none — the Bibata cursor is no longer built from AUR. Stage 08 now
# downloads the upstream precompiled release (ful1e5/Bibata_Cursor) into
# ~/.local/share/icons. This drops bibata-cursor-theme and its build-only
# python-clickgen / numpy / pillow chain. Migration after "Atomic Arch".
```

#### Stage 09 — lock & power
```
swaylock-effects
wlogout
```

---

## 3. Why each tool and not another

Justifications for non-obvious choices. Update only with CONTEXT first.

### 3.1. Compositor: SwayFX (not Sway, not Hyprland)

- **Sway**: lacks blur, opacity, corner-radius, shadows. We want those.
- **Hyprland**: heavier on Vega 8, different config language, different
  IPC. The user explicitly chose SwayFX.
- **SwayFX**: drop-in replacement for Sway with the visual extras we
  need; same `.config/sway/config` syntax with extra directives.

### 3.2. Bars: two waybars (not nwg-dock, not Eww)

- **nwg-dock**: GTK launcher dock. Different CSS dialect. Default click
  is "launch/focus", not "minimize". Forces extra scripting.
- **Eww**: powerful but expensive (~80–120 MB idle). Breaks our budget.
- **Two waybar instances**: same engine, same CSS, same icons. Pinned
  apps via `custom/*` modules; active windows via `wlr/taskbar`. This
  matches the visual reference in one binary.
- **waycal**: small GTK4 layer-shell calendar popup launched by clicking
  the top bar clock. It avoids using a separate persistent calendar daemon.

### 3.3. Floating window IPC helpers

- **python-i3ipc**: small Python IPC library used by the SwayFX placement
  daemon to cascade new floating windows and apply border visibility
  policy without polling.

### 3.4. Notifications: mako (not Dunst, not SwayNC)

- **Dunst**: X-first; on Wayland it works through xdg-desktop-portal but
  feels less native and weighs more.
- **SwayNC**: heavy (notification panel + control center). We just want
  popups.
- **mako**: layer-shell native, ~6–10 MB, scriptable via `makoctl`.

### 3.5. Power management: cpupower helper + asusd (not PPD/TLP)

- **cpupower helper**: exclusively owns the hard CPU scaling maximum, boost,
  USB autosuspend, and Bluetooth policy. Battery uses a 2.0 GHz ceiling with
  boost disabled; AC uses a 3.4 GHz ceiling with boost enabled.
- **asusd**: exclusively owns the vendor platform profile and linked EPP
  (`Quiet` / `Power` on battery, `Balanced` / `BalancePower` on AC), plus
  the 92% charge threshold. Keeping these knobs disjoint removes the
  asynchronous writer race without systemd ordering workarounds.
- **swayfx-refresh-rate**: user-session helper, not a root service,
  because refresh changes must go through Sway IPC. It inspects
  `/sys/class/power_supply`, then applies only modes already advertised by
  `swaymsg -t get_outputs` for the active resolution. The verified
  internal panel exposes ~60 Hz and ~48 Hz at 1920x1080, so AC uses ~60 Hz
  and battery uses ~48 Hz for better efficiency.
- **Low battery**: `swayfx-battery-alert` owns the user-facing policy (10%
  countdown to sleep, notifications, 5% alarm with a cancellable 30 s
  countdown before hibernating). UPower is enabled at boot only as the
  session-independent last resort at 3%; a single owner per level avoids the
  race seen on 2026-11-09. Idle,
  lid, and menu sleep use logind's `sleep` action so a long suspend
  hibernates at the low-battery alarm instead of draining to 0%.
- **power-profiles-daemon**: rejected for the main path. Without GNOME or
  Plasma power UI it adds little here, and the fixed cpupower ceiling is
  the actual policy the user wants.
- **TLP / auto-cpufreq**: rejected because they add another policy layer.
- **RyzenAdj**: deferred for explicit low-level TDP experiments only.

### 3.6. Display: TTY1 + `.zprofile` (greetd as optional)

- **No DM**: lowest RAM cost, simplest. Login on TTY1 fires Sway via
  `.zprofile`. Ideal until the rest of the desktop is stable.
- **greetd + ReGreet on cage**: optional stage 99. Run when the user
  wants a graphical login experience.
- **SDDM/GDM**: pulls in Qt or GTK + their dependencies; overkill for a
  single-user laptop.

### 3.7. Browser: Brave Origin (not Firefox / not Chromium)

- **Brave Origin release**: official minimalist Brave channel. Origin keeps
  Brave Shields and Chromium security updates while removing the extra
  Brave surfaces the user does not want. On Arch, Brave's upstream Linux
  installer uses the AUR package `brave-origin-bin` for the release channel.
- **Firefox**: viable, but the user has no preference between the two
  and Brave handles VAAPI + Wayland with simpler flags than Chromium.
- Standard `brave-bin` is removed when present. The old profile/cache and
  `brave-flags.conf` move to a private backup on confirmation. Keep launchers.
- The package wrapper loads `brave-origin-flags.conf` for Libsecret and GL;
  `scripts/.local/bin/swayfx-browser` supplies Wayland/VAAPI flags:
  ```
  --ozone-platform-hint=auto
  --enable-wayland-ime
  --force-dark-mode
  --ignore-gpu-blocklist
  --enable-features=AcceleratedVideoDecodeLinuxGL,AcceleratedVideoDecodeLinuxZeroCopyGL,AcceleratedVideoEncoder,VaapiIgnoreDriverChecks,WaylandWindowDecorations,WebUIDarkMode
  ```

### 3.8. Terminal: Ghostty

- **Ghostty** es el terminal principal. GPU rendering, soporte de temas,
  `gtk-single-instance = true`, formato de configuración maduro.
- `$mod+Return` lanza Ghostty.

### 3.9. File manager: Nautilus (preferred), Thunar (lighter alt)

- **Nautilus**: matches the user's stated preference; integrates well
  with GNOME apps (gnome-text-editor, papers, loupe).
- **Thunar**: ~1/3 the memory; honors CSD on SwayFX more cleanly. Swap
  in stage 07 if RAM becomes tight.

### 3.10. Lock: swaylock-effects (AUR), not swaylock

- Official `swaylock` works but does not blur. swaylock-effects adds
  `--screenshots`, `--effect-blur`, `--effect-pixelate`,
  `--effect-vignette`, and is what every reference uses.
- The two packages **conflict**. Install only `swaylock-effects`.
- Fingerprint unlock is not enabled by stage 09 by default. When the
  optional ELAN `04f3:0c90` driver is verified, install
  `system/pam.d/swaylock-fingerprint` over `/etc/pam.d/swaylock`.
  `pam_fprintd.so` is serialized, so the password fallback appears after
  the fingerprint attempt succeeds, fails or times out.

### 3.11. Fingerprint: ELAN 04f3:0c90, optional and experimental

- Official Arch `libfprint` does not currently expose useful support for
  this ASUS `ELAN:ARM-M4` reader. Use `fprintd` plus a custom local
  package built from Davide Depau's `elanmoc2` branch:
  `libfprint-elanmoc2-0c90-git`.
- The older `libfprint-elanmoc2-working-0c90-git` package points at the
  stale `elanmoc2-working` branch (`3d489eb`) and required a `sed`
  replacement from `0x0c00` to `0x0c90`. The newer `elanmoc2` branch at
  `11f0316` includes `0c90` in both the driver table and autosuspend
  hwdb, so no source edit is needed.
- Do not install with `pacman -U --noconfirm` when replacing official
  `libfprint`; pacman asks whether to remove `libfprint`, and the
  default answer is no. Install interactively and answer `s`.
- Keep PAM scoped to the two services the user wants:
  `system/pam.d/greetd-fingerprint` for ReGreet and
  `system/pam.d/swaylock-fingerprint` for swaylock-effects. Do not edit
  `/etc/pam.d/system-auth` by default.

### 3.12. ZRAM tuning: zstd + half of RAM + aggressive zram use

- `zstd` keeps a good compression ratio without making the desktop feel
  CPU-bound.
- Half of RAM capped at 8 GiB gives Docker workloads extra headroom.
- `vm.swappiness=180` makes the kernel prefer compressed in-RAM swap
  before heavier reclaim.
- `vm.page-cluster=0` disables swap readahead, which is appropriate for
  memory-backed zram.

### 3.13. CLI pager: less

- `less` is installed in stage 00 because minimal Arch systems do not
  always include it, while `git`, GitHub CLI workflows and `man` pages
  commonly expect a pager for long output.
- It is kept in the installer-critical set rather than a later graphical
  stage so repository work is comfortable even before SwayFX is installed.

### 3.14. Resource monitors: mission-center + btop

- **mission-center**: GUI, GNOME-native, replaces gnome-system-monitor
  with a lighter footprint.
- **btop**: TUI bound to the cpu/memory waybar pills via
  `on-click: ghostty -e btop`.

### 3.15. Mermaid CLI: local diagram rendering

- `mermaid-cli` provides `mmdc` for rendering Mermaid `.mmd` files to SVG.
- It is installed in stage 07 with other on-demand applications and does
  not affect idle RAM because it has no daemon.

### 3.15.1. Office suite: ONLYOFFICE

- `onlyoffice-bin` opens OOXML files with better layout fidelity than
  LibreOffice. It has no daemon, so idle RAM is unaffected.
- Stage 07 makes it the default for office MIME types; the
  `desktop-overrides` entry renames it to `Office` and uses the system title
  bar so Sway draws the border.

### 3.16. Remote access: Tailscale

- `tailscale` comes from Arch's official `extra` repository; no AUR package,
  custom unit, public port, or router configuration is needed.
- `tailscaled.service` stays enabled so manual `tailscale up` is immediate.
  The installer never authenticates or changes connection state.
- Tailscale 1.98.9 cannot apply the documented operator preference before the
  first profile login (upstream issue #18294). A wrapper elevates only the
  user-requested first `up` or an operator repair, and an exact `sudoers` rule
  permits only `/usr/bin/tailscale up --operator=joel` and
  `/usr/bin/tailscale set --operator=joel`. The resulting profile then stores
  Joel as its operator; later commands use the official binary directly.
- Plain `up` and `down` are lifecycle commands: `up` refuses an unavailable
  OpenCode backend, connects, resets Serve, proxies HTTPS root to the configured
  localhost port, and enables Tailscale SSH; `down` resets Serve, disables SSH,
  and disconnects. The wrapper exclusively owns this node's Serve config. Root
  proxying is required because OpenCode emits absolute asset URLs.
- Tailscale SSH provides CLI access without enabling the system OpenSSH daemon.
  OpenCode Basic Auth remains available as optional defense in depth.

---

## 4. Optional / deferred packages

Not part of stages 00–10 by default. Install manually when needed.

| Package           | Reason to install                                     |
|-------------------|-------------------------------------------------------|
| `docker`/-buildx  | container workflows                                   |
| `obs-studio`      | screen recording with VAAPI                           |
| `code`            | VS Code with `--ozone-platform=wayland`               |
| `bruno-bin` (AUR) | Postman replacement (~150 MB vs ~450 MB)              |
| `helvum`          | PipeWire patchbay GUI                                 |
| `playerctl`       | already in stage 06; mentioned for completeness       |
| `gnome-disk-utility` | partition / disk GUI                              |
| `gnome-keyring` | encrypted login keyring; optional greetd PAM integration and unified systemd/D-Bus activation |
| `fprintd` + `libfprint-elanmoc2-0c90-git` | experimental fingerprint auth for ASUS ELAN `04f3:0c90` |

---

## 5. Conflict matrix (do **not** install together)

| Group A             | Conflicts with             | Resolution                  |
|---------------------|----------------------------|-----------------------------|
| `swayfx`            | `sway` (official)          | Let paru replace `sway`.    |
| `swaylock-effects`  | `swaylock` (official)      | Install only the AUR one.   |
| `libfprint-elanmoc2-0c90-git` | `libfprint` (official) | Let pacman replace official `libfprint`; install interactively and answer `s`. |
| `cpupower` helper + `asusd` | `power-profiles-daemon` / `tlp` / `auto-cpufreq` / `ryzenadj` | Stage 00 removes rejected policy layers when confirmed. |
| `pipewire-pulse`    | `pulseaudio`               | We use the pipewire stack.  |
| `pipewire-jack`     | `jack2`                    | We use pipewire's JACK.     |
| `wireplumber`       | `pipewire-media-session`   | wireplumber is current.     |

---

### Optional Moonlight host (manual)

Sunshine v2026.914.233613 x86_64 AppImage (extract-and-run), existing
systemd, iproute2, jq, Mesa and SwayFX. Moonlight runs on the other device.
No idle process. Only the transient unit receives the `sunshine-input` group.

### Optional Moonlight client (manual)

`moonlight-qt` (official `extra`) for the reverse direction: another host runs
Sunshine and this laptop views/controls it. Plain desktop app, no daemon or
tray; it exits when its window closes. Install with
`sudo pacman -S --needed moonlight-qt`. Prefer HEVC: Vega 8 has no AV1 decode.

## 6. Idle RAM budget

**Target: < 600 MB.** Estimated baseline: ~578 MB. The ~22 MB headroom
between the estimate and the ceiling exists so we never have to trade
stability or convenience for a few MB.

| Component                       | Estimated  |
|---------------------------------|-----------:|
| Kernel + base userland          | ~250 MB    |
| swayfx                          | ~25 MB     |
| waybar (top)                    | ~35 MB     |
| waybar (bottom)                 | ~30 MB     |
| mako                            | ~8 MB      |
| swayidle                        | ~5 MB      |
| swaybg                          | ~10 MB     |
| pipewire + wireplumber          | ~30 MB     |
| nm-applet + blueman-applet      | ~40 MB     |
| cliphist watchers               | ~10 MB     |
| polkit-gnome                    | ~20 MB     |
| gammastep                       | ~5 MB      |
| tailscaled                      | ~80 MB     |
| asusd                           | ~12 MB     |
| upowerd (enabled at boot)       | ~18 MB     |
| **Total estimated**             | **~578 MB**|

### 6.1. RAM is not performance

These components are **idle most of the time**: pollers run every 1–30 s
and DBus listeners are passive. CPU at idle is effectively 0 % and they
do not show up in latency or battery in normal use. The only resource
they consume meaningfully is RAM. Do **not** remove anything from the
list under the assumption that it will make the desktop "feel faster" —
it will not, and you will lose features.

### 6.2. If `free -m` exceeds 600 MB

Do **not** start cutting features. First investigate the cause:

```bash
ps_mem 2>/dev/null || sudo pacman -S --needed ps_mem
ps_mem | tail -30           # top consumers
systemd-cgtop -m            # by cgroup
```

Common real causes (fix these first, before touching the stack):

- A leaking app (Brave Origin with many tabs, Electron app) is still running.
- `tracker3` indexer running its first scan after Nautilus install.
- A waybar custom module re-spawning on every interval (check the
  `exec:` field is not forking).

### 6.3. Last-resort cuts (only if a real overshoot is confirmed)

Ordered from "least painful to remove" to "do not touch unless cornered":

1. **`blueman-applet`** — replace with `bluetoothctl` from a terminal
   keybind. Saves ~20 MB. Loses tray icon for quick toggle.
2. **`nm-applet`** — replace with waybar's `network` module
   (`on-click: nm-connection-editor`, `on-click-right: nmtui`). Saves
   ~25 MB. Loses tray icon and quick connection menu.
3. **`gammastep`** — only meaningful at night. Saves ~5 MB.
4. **`cliphist` watchers** — saves ~10 MB. Loses clipboard history.

**Do NOT remove these even under pressure** — they are stability and
core UX:

- The **bottom waybar**: it is the taskbar (minimize / maximize / close
  semantics). Removing it breaks the "desktop-style" goal entirely.
- **`polkit-gnome`**: GUI apps that need authorization (mounting,
  `nm-connection-editor`, software installers) silently fail without a
  polkit agent.
- **`pipewire-pulse` / `wireplumber`**: audio.
- **`mako`**: notifications. Without it, `notify-send` is a no-op.
- **`asusd`**: ASUS profile/EPP switching and the battery charge threshold.

### 6.4. Changing the ceiling

If you genuinely need to keep the bigger pieces and the measured idle
sits around 560–600 MB, **leave it**. Stability and ergonomics beat
shaving a few MB on a 16 GB machine. Update [CONTEXT §1](CONTEXT.md) and
this section if the ceiling needs to move; do not silently start
removing components.
