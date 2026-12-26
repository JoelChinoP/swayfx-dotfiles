# Moonlight on a second device (optional)

The laptop runs [Sunshine](https://github.com/SunshineStream/Sunshine/releases/tag/v2026.914.233613).
Moonlight stays on the other device. This is independent of the numbered
installer. No reboot, Sway reload, global firewall change or Stow run needed.

## One-time setup on the laptop

Run from the repository root as your desktop user. This block stops on an
error. It downloads the pinned x86_64 AppImage, checks the release SHA-256
before making it executable and refuses an existing installation or group.
Do not use the AppImage's `--install` option: it grants broader access.

```bash
bash scripts/install/moonlight.sh
```

Expected: `root sunshine-input 660`. Do **not** add your user to the group.
Only the transient service gets it. The rule remains when the service exits;
it does not grant write access to your other desktop programs. Leave the
existing `input` membership alone. This is not an isolation boundary against
malicious processes running under your own account.

## Connect

With the `scripts` package linked, press **Super**, search for **Sunshine**
and choose **Duplicar pantalla** or **Extender escritorio**. Pick a saved
device or **Nuevo dispositivo**. Enter the client's IPv4, choose a keyboard,
edit the name and quality if needed, then select **Guardar**.
Authorize the transient unit via polkit. The laptop address appears in a
notification. Continue with step 2 below **only for initial pairing**.
After rebooting either machine, start Sunshine on demand if stopped, select
the saved profile and open **Desktop** on the existing Moonlight PC. Do not
delete the PC or enter a new PIN just because the host was offline.

The cast icon next to Wi-Fi is amber while waiting and blue when connected.
Click it or reopen Sunshine in Fuzzel for **Cancelar** (selected by default),
**Cambiar a extender/duplicar**, **Cambiar teclado** or **Desconectar**. Switching modes restarts the host
in the other mode without a new password or IP; in Moonlight open **Desktop**
again (pairing is kept). Automatic disconnect and timeout cleanup do not need confirmation.
**Cambiar teclado** applies immediately to the Sunshine virtual keyboard only
and saves the choice. When idle, **Editar perfiles** lets you rename,
change the IP, keyboard or quality, or delete a profile (not the pairing).
Reserve the client IP in DHCP to avoid applying preferences to another PC.

While stopped, **Dispositivos vinculados** reads Sunshine's actual pairings.
Select the client by name and UUID prefix, then confirm **Desvincular** to
revoke that certificate and any duplicate copies. The IP profile remains;
it grants no access. Neither
names nor IPs identify certificates. Do not run another Sunshine instance
against the same state outside this launcher.

The pinned release can duplicate a certificate on re-pairing (upstream
#5737). The launcher merges duplicates before startup, preserving disabled
status. If a duplicate causes certificate rejection while waiting, it stops
the host, repairs the state offline and retries the same mode once. Wait for
the cast icon, then reopen **Desktop**. No new PIN is needed for this retry.

Profiles live in `~/.config/swayfx-sunshine/devices.json`, keyed by IPv4.
Each entry has `name`, `keyboard` (`us-intl` with dead keys,
`us-altgr-intl` for direct quotes and Right Alt accents, `us`, `latam`,
`es`) and `quality` (`auto`, `fluid`, `saver`). Legacy `peers` entries are
imported on first save. Terminal quality arguments override the GUI preset;
omitting the terminal argument uses the power profile.

### Terminal alternative

1. Find the **client's IPv4** in the other device's Wi-Fi or Ethernet settings.
   Start with mirror from a terminal on the laptop. Substitute that client IP:

   ```bash
   ./scripts/.local/bin/swayfx-sunshine mirror 192.168.15.42
   ```

   `sudo` starts a transient system unit, not a root Sunshine process. Leave
   the terminal open. The launcher prints `client → laptop`. If the unit
   warns that IP filtering is unavailable, stop it. It relies on systemd
   cgroup BPF, permits loopback and that peer only, and does not open the
   firewall. A pre-existing firewall can still block the connection.
2. On the **laptop**, visit <https://127.0.0.1:47990> (local self-signed
   certificate). Set a unique administrator password on first use.
3. In Moonlight choose **Add PC** and enter the **laptop** address printed
   after the arrow. Discovery is not required. Select the PC and enter
   Moonlight's PIN in Sunshine's **PIN** tab on the laptop. Pair only your
   own device. Use a current Moonlight client with stream encryption enabled.
4. Select **Desktop**. For desktop use select absolute mouse / remote desktop
   mode if available. Click the stream to focus it. Both keyboards and mice
   share one pointer and keyboard focus; they are not independent seats.
   In extended mode keyboard input goes to the focused window, even if it
   is on the other screen.
   For per-app audio, leave **Play audio on host** off in Moonlight.
   Sunshine briefly switches the default to its virtual output; the launcher
   remembers the local device before startup and restores it when capture
   starts, without replacing a newly selected physical device. In `pavucontrol` →
   **Playback**, move only the playing apps you want to stream to the
   Sunshine output matching the client's channel layout (usually stereo).
   Until you route an app, remote audio may be silent. Moving a window between
   screens does not change its audio route. With host playback enabled,
   Moonlight receives the local mix instead. The cast tooltip reports the
   capture mode. Volume keys target the default device, not the focused screen;
   the notice and Waybar speaker tooltip identify that device. On disconnect,
   the launcher moves remaining virtual streams back to the selected local sink.
5. Stop the stream or press **Ctrl+C** in the host terminal. Start again
   with `extend` to get an additional workspace:

   ```bash
   ./scripts/.local/bin/swayfx-sunshine extend 192.168.15.42
   ```

   Move the pointer onto the extra screen to open windows there, or focus
   a window on the laptop and run `swaymsg move container to output right`
   using a Sway command launcher. Check placement with `swaymsg -t get_outputs`.
   Sunshine needs a connector name before listening. Sway creates it active,
   so the launcher immediately disables it and checks that it is inactive.
   It may appear briefly at startup. While waiting, it has no usable desktop.
   Opening **Desktop** enables it at the requested size. Normal disconnect, startup
   failure after output selection and Ctrl+C unplug it; Sway relocates its
   workspaces. Stop before suspending or changing physical monitors.

For Tailscale use the client's `100.x.y.z` instead, with both devices
already connected, and add the laptop's Tailscale IP manually. No Serve,
SSH or UPnP changes. Prefer LAN for latency. Only one host instance runs.

## Power and recovery

The **Automática** quality setting follows the power supply at startup.

| Quality | Virtual refresh | Mirror panel |
| --- | --- | --- |
| Fluido (default on AC) | 75 Hz | 60 Hz |
| Ahorro (default on battery) | 48 Hz | 48 Hz |

For Extend, set Moonlight to the receiver's native resolution. When Desktop
starts, Sunshine passes the requested dimensions to the virtual output, not
the monitor's hardware information. Mirror keeps the physical resolution.
Mirror holds its selected panel rate across power changes and Sway reloads.
The panel returns to its current power profile on exit or switching to Extend.
Match Moonlight FPS to the selected Hz when possible. Let Moonlight choose
bitrate for that resolution and FPS; the launcher imposes no fixed cap.
Waybar shows the output mode at connection, not measured stream FPS.
Terminal: append `fluid` or `saver` after the IP. Codec is chosen in Moonlight.
Restart the host to change quality. No idle polling, boot unit or sleep
inhibitor is added. The host waits five minutes for a connection, watches
the pinned version's disconnect/session-end messages and has an eight-hour
hard limit. If the client disappears, allow time for its network timeout.

- Stop manually: `sudo systemctl stop swayfx-sunshine.service`. Check
  `systemctl is-active swayfx-sunshine.service` (inactive or not found).
- After a forced kill inspect `swaymsg -t get_outputs`. Only if the launcher’s
  printed virtual output is still present, unplug that exact output with
  `swaymsg output HEADLESS-N unplug` (replace `N`).
- To undo this setup, stop the unit first, then run the following **only
  for the group and files created above**. Pairings and credentials remain
  private under `~/.config/swayfx-sunshine/`; archive that directory if
  you want a fresh pairing next time.

  ```bash
  sudo rm /etc/udev/rules.d/70-swayfx-sunshine.rules
  sudo udevadm control --reload-rules
  sudo udevadm trigger --settle --action=change --subsystem-match=misc --sysname-match=uinput
  sudo chown root:root /dev/uinput
  sudo chmod 0600 /dev/uinput
  sudo groupdel sunshine-input
  rm "$HOME/.local/opt/swayfx-sunshine/Sunshine.AppImage"
  rmdir "$HOME/.local/opt/swayfx-sunshine"
  ```

## Reverse direction: this laptop as the Moonlight client

Install the client from the official repositories:

```bash
sudo pacman -S --needed moonlight-qt
```

Install Sunshine on the other computer, pair from **Moonlight** in Fuzzel and
choose HEVC (Vega 8 cannot decode AV1). Moonlight only runs while its window is
open; it adds no service. `Ctrl+Alt+Shift+Z` toggles keyboard/mouse capture and
`Ctrl+Alt+Shift+Q` quits the stream. Sway may keep some `Super` shortcuts.
