#!/usr/bin/env bash
# One-time maintenance for the existing ASUS installation, outside the stage chain.
# Verified against: bootctl(1), findmnt(8), https://tailscale.com/docs/reference/linux-dns
# Reviewed: 2026-12-14
set -euo pipefail

[[ $EUID != 0 && -f /etc/arch-release ]] || exit 1
[[ $(findmnt -n -M /boot -o FSTYPE) == vfat ]] || exit 1
[[ -f /etc/resolv.conf || -L /etc/resolv.conf ]] || exit 1

wait_for_dns() {
    # nm-online can succeed with local bridges before Wi-Fi reconnects.
    local deadline=$((SECONDS + 45))
    until timeout 3 getent ahosts archlinux.org >/dev/null; do
        if (( SECONDS >= deadline )); then
            echo "DNS lookup timed out while waiting for network connectivity." >&2
            return 1
        fi
        sleep 1
    done
}

configure_dns() {
    local stub=/run/systemd/resolve/stub-resolv.conf
    sudo systemctl enable --now systemd-resolved.service
    [[ -s $stub ]]
    if [[ $(readlink -f /etc/resolv.conf) != "$stub" ]]; then
        # Direct mode can restore the previous resolv.conf when tailscaled stops.
        sudo systemctl stop tailscaled
        if ! sudo ln -sfnT "$stub" /etc/resolv.conf ||
           ! sudo systemctl restart systemd-resolved ||
           ! sudo systemctl restart NetworkManager ||
           ! sudo systemctl start tailscaled ||
           ! wait_for_dns ||
           [[ $(readlink -f /etc/resolv.conf) != "$stub" ]] ||
           ! LC_ALL=C resolvectl status | grep -F 'resolv.conf mode: stub'; then
            sudo systemctl stop tailscaled
            sudo cp -a --remove-destination "$backup/resolv.conf" /etc/resolv.conf
            sudo systemctl restart NetworkManager
            sudo systemctl start tailscaled
            echo "DNS check failed; previous resolv.conf restored." >&2
            return 1
        fi
    else
        wait_for_dns
        LC_ALL=C resolvectl status | grep -F 'resolv.conf mode: stub'
    fi
    echo "DNS resolution verified."
}

if [[ $# == 1 && $1 == --dns-only ]]; then
    backup=$(sudo mktemp -d /root/swayfx-dns.XXXXXXXX)
    echo "DNS backup: $backup"
    sudo cp -a /etc/resolv.conf "$backup/"
    configure_dns
    exit $?
fi

tmp=$(mktemp -d)
trap 'rm -f "$tmp/fstab" "$tmp/locale.gen"; rmdir "$tmp"' EXIT
awk '
    $2 == "/boot" && $3 == "vfat" {
        count++
        sub(/fmask=0022,dmask=0022/, "fmask=0177,dmask=0077")
        if ($4 !~ /(^|,)fmask=0177,dmask=0077(,|$)/) exit 1
    }
    {print}
    END {if (count != 1) exit 1}
' /etc/fstab > "$tmp/fstab"
findmnt --verify --tab-file "$tmp/fstab"
sed 's/^#en_US\.UTF-8 UTF-8/en_US.UTF-8 UTF-8/' /etc/locale.gen > "$tmp/locale.gen"
grep -q '^en_US.UTF-8 UTF-8' "$tmp/locale.gen"
grep -q '^es_PE.UTF-8 UTF-8' "$tmp/locale.gen"
if [[ ${1:-} == --check ]]; then
    echo "Validated /boot masks and both locales; no system changes."
    exit 0
fi
[[ $# == 0 ]] || exit 2
[[ $(cat /sys/class/power_supply/AC0/online) == 1 ]] || {
    echo "Connect AC before the full system upgrade." >&2
    exit 1
}
backup=$(sudo mktemp -d /root/swayfx-maintenance.XXXXXXXX)
echo "System backup: $backup"
sudo cp -a /etc/{fstab,locale.gen,resolv.conf} "$backup/"
sudo cp -a /boot/EFI "$backup/"
sudo install -m 644 "$tmp/fstab" /etc/fstab
sudo systemctl daemon-reload
sudo install -m 644 "$tmp/locale.gen" /etc/locale.gen
sudo locale-gen
LC_ALL=en_US.UTF-8 locale charmap | grep -Fx UTF-8
sudo pacman -Syu --needed glow
command -v glow
sudo bootctl update
sudo systemctl enable systemd-boot-update.service
sudo paccache -rk3

configure_dns
echo "Reboot to apply EFI mount permissions and start the independent lock listener."
