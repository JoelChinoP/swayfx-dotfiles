#!/usr/bin/env bash
# Stage 09 - Lock, power menu, battery policy, hibernation and zram.
#
# Installs zram-generator, swaylock-effects and wlogout. Writes the
# zram-generator, zram sysctl, UPower battery, logind, mkinitcpio and tmpfiles
# (LZ4 hibernation compressor) templates with backup. Creates the hibernation
# swap file, rebuilds the UKI when the resume hook changes, and enables UPower
# at boot.
#
# Verified against: Arch zram-generator and swaylock-effects usage,
#   https://wiki.archlinux.org/title/Power_management/Suspend_and_hibernate,
#   https://wiki.archlinux.org/title/Swap#Swap_file
# Reviewed: 2026-11-08

set -euo pipefail
IFS=$'\n\t'

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
# shellcheck disable=SC1091
source "$ROOT/scripts/install/lib/common.sh"
# shellcheck disable=SC1091
source "$ROOT/scripts/install/lib/pkg.sh"

log_info "Stage 09 - lock, power, hibernation and zram"

if (( DRY_RUN )); then
    log_warn "skipping sudo verification (dry-run)"
else
    log_info "verifying sudo (may prompt for password)"
    sudo true || { log_fatal "sudo failed"; exit 1; }
fi

pacman_install zram-generator

ensure_wlogout_pgp_key() {
    local key="F4FDB18A9937358364B276E9E25D679AF73C6D2F"

    if gpg --list-keys "$key" >/dev/null 2>&1; then
        log_ok "wlogout PGP key already present"
        return 0
    fi

    if ! command -v curl >/dev/null 2>&1; then
        log_warn "curl missing; paru may need to import the wlogout PGP key interactively"
        return 0
    fi

    log_info "importing wlogout upstream PGP key from GitHub"
    if ! curl -fsSL https://github.com/ArtsyMacaw.gpg | gpg --import; then
        log_warn "could not import wlogout PGP key; paru will attempt its normal key import"
    fi
}

if (( ! DRY_RUN )); then ensure_wlogout_pgp_key; fi
paru_install swaylock-effects wlogout

backup_system_file() {
    local dest="$1" ts backup_path

    [[ -e "$dest" ]] || return 0
    ts="${BACKUP_TS:-$(date +%Y%m%d-%H%M%S)}"
    backup_path="$BACKUP_DIR/$ts${dest}"
    mkdir -p "$(dirname "$backup_path")"
    sudo cp -a "$dest" "$backup_path"
    log_warn "backed up $dest to $backup_path"
}

install_system_template() {
    local src="$1" dest="$2" mode="${3:-0644}"

    if [[ ! -f "$src" ]]; then
        log_fatal "template missing: $src"
        exit 1
    fi

    # Leave identical files untouched so their mtime stays stable.
    if cmp -s "$src" "$dest"; then
        log_ok "unchanged $dest"
        return 0
    fi

    if (( DRY_RUN )); then
        log_info "would install $src -> $dest"
        return 0
    fi

    backup_system_file "$dest"
    sudo install -Dm "$mode" "$src" "$dest"
    log_ok "installed $dest"
}

zram_changed=0
if ! cmp -s "$ROOT/system/zram-generator.conf" /etc/systemd/zram-generator.conf; then
    zram_changed=1
fi
install_system_template "$ROOT/system/zram-generator.conf" /etc/systemd/zram-generator.conf 0644
install_system_template "$ROOT/system/sysctl.d/99-swayfx-zram.conf" /etc/sysctl.d/99-swayfx-zram.conf 0644
install_system_template "$ROOT/system/systemd/logind.conf.d/10-swayfx-power-key.conf" /etc/systemd/logind.conf.d/10-swayfx-power-key.conf 0644
install_system_template "$ROOT/system/systemd/logind.conf.d/20-swayfx-lid-sleep.conf" /etc/systemd/logind.conf.d/20-swayfx-lid-sleep.conf 0644
install_system_template "$ROOT/system/UPower/UPower.conf.d/50-swayfx-battery.conf" /etc/UPower/UPower.conf.d/50-swayfx-battery.conf 0644
install_system_template "$ROOT/system/tmpfiles.d/50-swayfx-hibernate.conf" /etc/tmpfiles.d/50-swayfx-hibernate.conf 0644

# Hibernation needs a disk swap target: systemd never hibernates into zram.
# zram keeps priority 100, so this file only takes overflow and the image.
SWAPFILE=/swapfile
SWAPFILE_SIZE_GIB=16
RESUME_DROPIN_SRC="$ROOT/system/mkinitcpio.conf.d/50-swayfx-resume.conf"
RESUME_DROPIN=/etc/mkinitcpio.conf.d/50-swayfx-resume.conf

swapfile_active() {
    swapon --show=NAME --noheadings | grep -qx "$SWAPFILE"
}

ensure_swapfile() {
    local avail_gib

    if [[ ! -e "$SWAPFILE" ]]; then
        avail_gib="$(df --output=avail -BG / | tail -n 1 | tr -dc '0-9')"
        if (( avail_gib < SWAPFILE_SIZE_GIB + 8 )); then
            log_fatal "need $(( SWAPFILE_SIZE_GIB + 8 )) GiB free on / for $SWAPFILE; only ${avail_gib} GiB available"
            exit 1
        fi
        run sudo mkswap -U clear --size "${SWAPFILE_SIZE_GIB}G" --file "$SWAPFILE"
        if (( ! DRY_RUN )); then log_ok "created ${SWAPFILE_SIZE_GIB} GiB $SWAPFILE"; fi
    fi

    if swapfile_active; then
        log_ok "$SWAPFILE is active"
    else
        run sudo swapon "$SWAPFILE"
    fi

    if grep -qE "^[[:space:]]*${SWAPFILE}[[:space:]]+none[[:space:]]+swap[[:space:]]" /etc/fstab; then
        log_ok "$SWAPFILE is in /etc/fstab"
    elif (( DRY_RUN )); then
        log_info "would append $SWAPFILE to /etc/fstab"
    else
        backup_system_file /etc/fstab
        printf '%s none swap defaults 0 0\n' "$SWAPFILE" | sudo tee -a /etc/fstab >/dev/null
        log_ok "added $SWAPFILE to /etc/fstab"
    fi
}

preset_uki() {
    sed -nE "s/^default_uki=[\"']?([^\"']+)[\"']?[[:space:]]*$/\1/p" \
        /etc/mkinitcpio.d/linux.preset 2>/dev/null | head -n 1
}

# Inspect the UKI's embedded initramfs. Its mtime cannot be used: mkinitcpio
# writes a reproducible (fixed, past) timestamp.
uki_has_resume_hook() {
    local uki="$1" tmp rc=1

    command -v objcopy >/dev/null 2>&1 && command -v lsinitcpio >/dev/null 2>&1 || return 2
    [[ -n "$uki" ]] || return 2
    if [[ ! -e "$uki" ]] && ! sudo test -f "$uki"; then return 2; fi
    tmp="$(mktemp)"
    if [[ -r "$uki" ]]; then
        objcopy -O binary --only-section=.initrd "$uki" "$tmp" 2>/dev/null || true
    elif (( ! DRY_RUN )); then
        sudo objcopy -O binary --only-section=.initrd "$uki" "$tmp" 2>/dev/null || true
    fi
    if [[ -s "$tmp" ]] && lsinitcpio "$tmp" 2>/dev/null | grep -x 'hooks/resume' >/dev/null; then
        rc=0
    fi
    rm -f "$tmp"
    return "$rc"
}

ensure_swapfile

rebuild_uki=0
if ! cmp -s "$RESUME_DROPIN_SRC" "$RESUME_DROPIN"; then
    rebuild_uki=1
fi
install_system_template "$RESUME_DROPIN_SRC" "$RESUME_DROPIN" 0644
uki="$(preset_uki)"
uki_rc=0
if (( DRY_RUN )); then
    uki_rc=2
else
    uki_has_resume_hook "$uki" || uki_rc=$?
fi
if (( uki_rc == 1 )); then
    # The hook is configured but the current UKI was built without it.
    rebuild_uki=1
fi
if (( rebuild_uki )); then
    log_info "rebuilding the initramfs/UKI with the resume hook"
    run sudo mkinitcpio -P
elif (( uki_rc == 2 )); then
    log_warn "could not inspect the UKI resume hook"
else
    log_ok "initramfs already includes the resume hook"
fi

run sudo systemctl daemon-reload
# Apply the LZ4 hibernation compressor now; tmpfiles also sets it on every boot.
run sudo systemd-tmpfiles --create /etc/tmpfiles.d/50-swayfx-hibernate.conf
run sudo sysctl --load /etc/sysctl.d/99-swayfx-zram.conf
if (( zram_changed )); then
    # Resetting /dev/zram0 fails while it is busy; a reboot applies it too.
    if ! run sudo systemctl restart systemd-zram-setup@zram0.service; then
        log_warn "zram0 is busy; reboot to apply the new zram configuration"
    fi
else
    log_ok "zram configuration unchanged; zram0 left running"
fi
run sudo systemctl enable upower.service
run sudo systemctl restart upower.service
log_warn "reboot or restart systemd-logind.service to apply the power-key and lid policies"
log_warn "test hibernation once: save your work, run 'systemctl hibernate', then power on"

if (( DRY_RUN )); then
    log_warn "skipping post-install validation (dry-run)"
    log_ok "Stage 09 dry-run complete"
    exit 0
fi

errs=0

if { swaylock --help 2>&1 || true; } | grep -q -- '--screenshots'; then
    log_ok "swaylock-effects binary responds"
else
    log_error "swaylock-effects features not detected in swaylock --help"
    (( ++errs ))
fi

if command -v wlogout >/dev/null 2>&1; then
    log_ok "wlogout is installed"
else
    log_error "wlogout is not on PATH"
    (( ++errs ))
fi

if zramctl | grep -q zram0; then
    log_ok "zram0 is active"
else
    log_error "zram0 is not active"
    (( ++errs ))
fi

if [[ "$(sysctl -n vm.swappiness 2>/dev/null)" == "180" ]]; then
    log_ok "vm.swappiness is 180"
else
    log_error "vm.swappiness is not 180"
    (( ++errs ))
fi

if [[ "$(sysctl -n vm.page-cluster 2>/dev/null)" == "0" ]]; then
    log_ok "vm.page-cluster is 0"
else
    log_error "vm.page-cluster is not 0"
    (( ++errs ))
fi

if [[ -f /etc/systemd/logind.conf.d/10-swayfx-power-key.conf ]] && \
    grep -q '^HandlePowerKey=ignore$' /etc/systemd/logind.conf.d/10-swayfx-power-key.conf; then
    log_ok "logind physical power key policy is installed"
else
    log_error "logind physical power key policy is missing"
    (( ++errs ))
fi

if [[ -f /etc/systemd/logind.conf.d/20-swayfx-lid-sleep.conf ]] && \
    grep -qx 'HandleLidSwitch=sleep' /etc/systemd/logind.conf.d/20-swayfx-lid-sleep.conf; then
    log_ok "logind lid policy uses the sleep action"
else
    log_error "logind lid sleep policy is missing"
    (( ++errs ))
fi

if [[ -f /etc/UPower/UPower.conf.d/50-swayfx-battery.conf ]] && \
   grep -qx 'PercentageAction=3.0' /etc/UPower/UPower.conf.d/50-swayfx-battery.conf && \
   grep -qx 'CriticalPowerAction=Hibernate' /etc/UPower/UPower.conf.d/50-swayfx-battery.conf; then
    log_ok "UPower hibernates at 3% as the last resort"
else
    log_error "UPower 3% last-resort hibernate policy is missing"
    (( ++errs ))
fi

if [[ "$(systemctl is-enabled upower.service 2>/dev/null)" == "enabled" ]]; then
    log_ok "upower.service is enabled at boot"
else
    log_error "upower.service is not enabled"
    (( ++errs ))
fi

if swapfile_active; then
    log_ok "$SWAPFILE is an active swap area"
else
    log_error "$SWAPFILE is not active"
    (( ++errs ))
fi

if bash -c 'shopt -s nullglob
    source /etc/mkinitcpio.conf
    for conf in /etc/mkinitcpio.conf.d/*.conf; do source "$conf"; done
    [[ " ${HOOKS[*]} " == *" resume "* ]]'; then
    log_ok "mkinitcpio HOOKS include resume"
else
    log_error "mkinitcpio HOOKS do not include resume"
    (( ++errs ))
fi

if [[ "$(cat /sys/module/hibernate/parameters/compressor 2>/dev/null)" == "lz4" ]]; then
    log_ok "hibernation images use LZ4 compression"
else
    log_error "hibernation compressor is not lz4"
    (( ++errs ))
fi

uki_rc=0
uki_has_resume_hook "$uki" || uki_rc=$?
if (( uki_rc == 0 )); then
    log_ok "the UKI initramfs contains the resume hook"
elif (( uki_rc == 2 )); then
    log_warn "could not inspect the UKI (objcopy/lsinitcpio missing or no UKI preset)"
else
    log_error "the UKI initramfs lacks the resume hook; run 'sudo mkinitcpio -P'"
    (( ++errs ))
fi

if [[ "$(busctl call org.freedesktop.login1 /org/freedesktop/login1 \
    org.freedesktop.login1.Manager CanHibernate 2>/dev/null)" == 's "yes"' ]]; then
    log_ok "logind reports hibernation as available"
else
    log_error "logind cannot hibernate (CanHibernate is not yes)"
    (( ++errs ))
fi

if (( errs > 0 )); then
    log_fatal "Stage 09 validation failed ($errs error(s))"
    exit 1
fi

log_ok "Stage 09 complete - lock, power menu, hibernation and zram are ready"
