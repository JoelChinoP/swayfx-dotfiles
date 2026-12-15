#!/usr/bin/env bash
# Verified against: https://github.com/SunshineStream/Sunshine/releases/tag/v2026.914.233613
# Reviewed: 2026-12-15
set -euo pipefail
IFS=$'\n\t'
cd "$(dirname "$0")/../.."
source scripts/.local/bin/swayfx-sunshine

rule=70-swayfx-sunshine.rules
(( UID != 0 )) || die "Run as your desktop user."
[[ -x scripts/.local/bin/swayfx-sunshine && -c /dev/uinput && ! -w /dev/uinput ]] ||
    die "Check launcher permissions and /dev/uinput before installing."
[[ ! -e /etc/udev/rules.d/$rule && ! -e $HOME/.config/swayfx-sunshine && ! -e $image ]] ||
    die "Existing host files found; see moonlight.md before changing them."
if getent group sunshine-input; then die "Group already exists; inspect before reuse."; fi
udevadm verify --resolve-names=late "system/udev/rules.d/$rule"
mkdir -p -m 700 "${image%/*}"
download=$(mktemp "${image%/*}/download.XXXXXX")
trap 'rm -f "$download"' EXIT
curl -fL --proto '=https' --proto-redir '=https' -o "$download" \
    https://github.com/SunshineStream/Sunshine/releases/download/v2026.914.233613/Sunshine_2026.914.233613_x86_64.AppImage
[[ $(sha256sum "$download") == "$digest  $download" ]] || die "Unexpected Sunshine AppImage."
sudo groupadd --system sunshine-input
sudo install -m 0644 "system/udev/rules.d/$rule" "/etc/udev/rules.d/$rule"
sudo udevadm control --reload-rules
# Arch may have a static device node even when the module is not loaded.
sudo modprobe uinput
sudo udevadm trigger --settle --action=change --subsystem-match=misc --sysname-match=uinput
[[ $(stat -c '%U %G %a' /dev/uinput) == 'root sunshine-input 660' && ! -w /dev/uinput ]] ||
    die "Unexpected uinput permissions. Stop here and review moonlight.md."
chmod 700 "$download"
ln "$download" "$image"
echo "Ready: root sunshine-input 660. Run ./scripts/.local/bin/swayfx-sunshine mirror CLIENT_IP"
