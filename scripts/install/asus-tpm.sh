#!/usr/bin/env bash
# Opt-in migration after a successful one-shot boot, never run by run.sh.
# Verified against: https://wiki.archlinux.org/title/Mkinitcpio
# Reviewed: 2026-12-25
set -euo pipefail
cd "$(dirname "$0")/../.."
source scripts/install/lib/uki.sh

die() { echo "$*" >&2; exit 1; }
[[ $EUID != 0 && $(< /sys/class/dmi/id/product_name) == *M1502YA* ]] ||
    die "Run as the desktop user on the tested M1502YA."
mountpoint -q /boot || die "ESP not mounted."
uki=/boot/EFI/Linux/arch-linux.efi
[[ $(preset_uki) == "$uki" ]] || die "Unexpected default UKI."
if grep -Eq '^[[:space:]]*(ALL_config|default_config)=|^default_options=.*(--config|-c )' /etc/mkinitcpio.d/linux.preset; then
    die "The kernel preset may bypass mkinitcpio drop-ins."
fi
src=system/mkinitcpio.conf.d/40-swayfx-asus-tpm.conf
dest=/etc/mkinitcpio.conf.d/${src##*/}
[[ ! -e $dest && ! -L $dest ]] || die "TPM drop-in already exists; inspect it first."
[[ ! -e $dest.disabled && ! -L $dest.disabled ]] || die "Previous rollback exists."
[[ ! -e /var/lib/pacman/db.lck ]] || die "Package transaction in progress."
sudo cmp "/usr/lib/modules/$(uname -r)/vmlinuz" /boot/vmlinuz-linux
cmp /etc/kernel/cmdline /proc/cmdline
for tool in objcopy lsinitcpio mkinitcpio; do
    command -v "$tool" >/dev/null || die "Missing $tool."
done
tested=/boot/EFI/Linux/arch-linux-tpm-test2.efi
manifest() { sudo lsinitcpio -l "$1" | LC_ALL=C sort -u; }
reference=$(manifest "$tested")
[[ -n $reference ]] || die "Cannot inspect the tested UKI."
sudo test -s "$uki"
[[ $(df -Pk /boot | awk 'END {print $4}') -ge 262144 ]] || die "Need 256 MiB free on the ESP."
backup=$(sudo mktemp -d /boot/asus-rollback.XXXXXXXX)
echo "Backup: $backup/arch-linux.efi"
sudo cp -- "$uki" "$backup/arch-linux.efi"
sudo cmp "$uki" "$backup/arch-linux.efi"
sudo sync -f /boot

# Keep the working UKI in place until its replacement passes inspection.
candidate=$backup/candidate.efi
rollback() {
    echo "Migration failed; disabling the new drop-in." >&2
    sudo mv -n -- "$dest" "$dest.disabled" || echo "Check $dest before rebuilding!" >&2
}
sudo install -m 0644 "$src" "$dest"
trap rollback EXIT
[[ $(resume_mode) == systemd ]] || die "Unexpected initramfs mode."
sudo mkinitcpio --nopost -k /boot/vmlinuz-linux -U "$candidate" \
    --splash /usr/share/systemd/bootctl/splash-arch.bmp
uki_can_resume "$candidate" systemd || die "TPM or resume validation failed."
rebuilt=$(manifest "$candidate")
if [[ $reference != "$rebuilt" ]]; then
    diff -u <(printf '%s\n' "$reference") <(printf '%s\n' "$rebuilt") || true
    die "Unexpected initramfs file changes compared with the tested UKI."
fi
sudo mv -T -- "$candidate" "$uki"
trap - EXIT
sudo sync -f /boot
echo "Default UKI updated. Keep the backup and test entries until reboot verification."
