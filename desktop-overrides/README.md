# desktop-overrides

Archivos `.desktop` personalizados que anulan las entradas del sistema en
`/usr/share/applications/`. GNU Stow los enlaza en
`~/.local/share/applications/`, que tiene prioridad sobre el directorio global.

## Por qué existe

Las entradas del sistema tienen nombres en inglés, iconos incorrectos o
comandos de lanzamiento que no se ajustan a este entorno (SwayFX/Wayland).
En lugar de parchear `/usr/share/applications/` con `sudo`, se colocan
overrides en el directorio de usuario: XDG los prefiere automáticamente.

## Aplicar manualmente

```bash
# Desde la raíz del repo:
stow -R --no-folding --target "$HOME" -d . desktop-overrides
update-desktop-database ~/.local/share/applications/
```

El Stage 10 del instalador (`scripts/install/stages/10-final.sh`) hace esto
automáticamente junto con el resto de los paquetes Stow.

## Archivos incluidos

| Archivo                              | App                  | Cambio principal                              |
|--------------------------------------|----------------------|-----------------------------------------------|
| `brave-origin.desktop`               | Brave Origin         | Lanza vía `swayfx-browser` con flags Wayland/VAAPI |
| `blueman-manager.desktop`            | Bluetooth            | Nombre en español, keywords en español        |
| `btop.desktop`                       | btop                 | Lanza dentro de Ghostty (`ghostty -e btop`)   |
| `com.mitchellh.ghostty.desktop`      | Ghostty              | `--gtk-single-instance=true`, nombre español  |
| `io.missioncenter.MissionCenter.desktop` | Mission Center   | Nombre en español, keywords en español        |
| `kvantummanager.desktop`             | Kvantum Manager      | Nombre en español                             |
| `mpv.desktop`                        | mpv                  | Modo pseudo-GUI + MimeTypes multimedia        |
| `network.cycles.wdisplays.desktop`   | wdisplays            | Nombre en español                             |
| `nm-connection-editor.desktop`       | Network Manager      | Nombre en español                             |
| `nwg-look.desktop`                   | nwg-look             | Nombre en español                             |
| `org.gnome.Calculator.desktop`       | Calculadora          | Nombre en español                             |
| `org.gnome.FileRoller.desktop`       | File Roller          | Nombre en español + MimeTypes comprimidos     |
| `org.gnome.Loupe.desktop`            | Loupe                | Nombre en español + MimeTypes imágenes        |
| `org.gnome.Nautilus.desktop`         | Nautilus             | `--new-window` + MimeType directorio          |
| `org.gnome.Papers.desktop`           | Papers               | Nombre en español + MimeTypes PDF/EPUB        |
| `org.gnome.TextEditor.desktop`       | Editor de Texto      | `swayfx-text-editor`: pestaña nueva o restaura sesión |
| `glow.desktop`                       | Vista previa Markdown | `ghostty -e glow -p`, oculto sin `glow`      |
| `xgps.desktop`, `xgpsspeed.desktop`  | gpsd (de waybar)     | `NoDisplay=true`                              |
| `org.pulseaudio.pavucontrol.desktop` | pavucontrol          | Nombre en español                             |
| `satty.desktop`                      | satty                | Nombre en español                             |
| `vesktop.desktop`                    | Discord (Vesktop)    | Nombre en español, `StartupWMClass=Vesktop`   |

## Nextcloud: manual launch

Nextcloud's system desktop entry advertises `org.freedesktop.CloudProviders`.
Nautilus discovers it and D-Bus starts `nextcloud --background`, independently
of Nextcloud's **Launch on system startup** setting. This can trigger a keyring
unlock prompt just from opening Files.

The user service at
`.local/share/dbus-1/services/com.nextcloudgmbh.Nextcloud.service` overrides the
system activation command with `/usr/bin/false`. Manual launch still starts
Nextcloud normally and publishes its D-Bus service, allowing file-manager
integration while it is running. Keep session autostart disabled too.

A desktop-entry override alone is insufficient: libcloudproviders scans system
desktop files directly, rather than respecting user desktop-entry precedence.
Use the D-Bus activation override instead of modifying package-owned files.

After applying, quit Nextcloud and reopen Nautilus to verify that it stays
stopped. Launching Nextcloud explicitly still enables synchronization until
it is quit. With fingerprint login, the encrypted keyring may ask for its
password on the first deliberate use by an application; the
fingerprint does not supply a password to decrypt it.

## GNOME Keyring: one activation owner

`org.freedesktop.secrets.service` and `org.gnome.keyring.service` both name
`gnome-keyring-daemon.service` as their `SystemdService`. The user socket and
D-Bus requests therefore share one daemon instead of racing separate processes.
The upstream `Exec` remains the fallback for a session bus without systemd
activation support.

For automatic unlocking, install the password-login `system/pam.d/greetd`
template and use an encrypted `login` keyring with the account password.
Fingerprint unlock in swaylock does not need to unlock the keyring again.
An existing differently named keyring must be backed up and migrated with
the daemon stopped; changing only its display label does not change its ID.

## Agregar un nuevo override

1. Copiar el `.desktop` original: `cp /usr/share/applications/foo.desktop desktop-overrides/.local/share/applications/`
2. Editar solo los campos necesarios.
3. Re-aplicar: `stow -R --no-folding --target "$HOME" -d . desktop-overrides && update-desktop-database ~/.local/share/applications/`
