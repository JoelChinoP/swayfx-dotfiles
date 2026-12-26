#!/usr/bin/env bash
# Hibernation-resume checks for the mkinitcpio initramfs/UKI (stage 09).
# Source this file; do not execute it.
#
# Verified against: mkinitcpio 42.2 install hooks `resume` and `systemd`
#   (/usr/lib/initcpio/install/{resume,systemd}); lsinitcpio 42.2 lists UKIs.
# Reviewed: 2026-12-25

MKINITCPIO_CONF=/etc/mkinitcpio.conf
MKINITCPIO_CONF_D=/etc/mkinitcpio.conf.d

preset_uki() {
    sed -nE "s/^default_uki=[\"']?([^\"']+)[\"']?[[:space:]]*$/\1/p" \
        /etc/mkinitcpio.d/linux.preset 2>/dev/null | head -n 1
}

# Print the resume mechanism the effective HOOKS select: "systemd" (the systemd
# hook resumes by itself) or "busybox" (udev + resume hook). Fails otherwise.
resume_mode() {
    bash -c 'shopt -s nullglob
        source "$1" || exit 1
        for conf in "$2"/*.conf; do source "$conf" || exit 1; done
        hooks=" ${HOOKS[*]} "
        if [[ $hooks == *" systemd "* ]]; then
            [[ $hooks != *" udev "* ]] || exit 1
            echo systemd
        elif [[ $hooks == *" udev "* && $hooks == *" resume "* ]]; then echo busybox
        else exit 1
        fi' _ "$MKINITCPIO_CONF" "$MKINITCPIO_CONF_D" 2>/dev/null
}

# Read an `lsinitcpio -l` listing on stdin; succeed only if it holds every file
# the given mode needs to resume from the HibernateLocation EFI variable.
initramfs_listing_can_resume() {
    local mode="$1" listing path
    local -a need=(init usr/lib/systemd/systemd-hibernate-resume)

    case "$mode" in
        busybox) need+=(hooks/resume) ;;
        systemd) need+=(
            usr/lib/systemd/systemd
            usr/lib/systemd/system-generators/systemd-hibernate-resume-generator
            usr/lib/systemd/system/systemd-hibernate-resume.service) ;;
        *) return 1 ;;
    esac
    if [[ -f "$MKINITCPIO_CONF_D/40-swayfx-asus-tpm.conf" ]]; then
        [[ "$mode" == systemd ]] || return 1
        need+=(
            usr/lib/systemd/system-generators/systemd-tpm2-generator
            usr/lib/systemd/system/tpm2.target
            usr/lib/udev/rules.d/60-tpm2-id.rules
            usr/lib/udev/rules.d/99-systemd.rules
            usr/lib/systemd/systemd-tpm2-setup
            usr/lib/systemd/system/sysinit.target.wants/systemd-tpm2-setup-early.service
            usr/lib/systemd/system/systemd-tpm2-setup-early.service
            usr/lib/nvpcr/{cryptsetup,hardware,login,verity}.nvpcr)
    fi
    listing="$(sed -E 's|^\.?/||')"
    for path in "${need[@]}"; do
        grep -qxF "$path" <<<"$listing" || return 1
    done
}

# 0: complete; 1: known incomplete; 2: unavailable. An unmounted ESP or
# failed inspection must never trigger a rebuild into the wrong filesystem.
uki_can_resume() {
    local uki="$1" mode="$2" listing
    local -a sudo_cmd=()

    command -v objcopy >/dev/null 2>&1 && command -v lsinitcpio >/dev/null 2>&1 || return 2
    [[ -n "$uki" && -n "$mode" ]] || return 2
    if [[ ! -r "$uki" ]]; then
        (( ${DRY_RUN:-0} )) && return 2
        sudo_cmd=(sudo)
        sudo test -f "$uki" || return 2
    fi
    listing="$("${sudo_cmd[@]}" lsinitcpio -l "$uki" 2>/dev/null)" || return 2
    [[ -n "$listing" ]] || return 2
    initramfs_listing_can_resume "$mode" <<<"$listing"
}
