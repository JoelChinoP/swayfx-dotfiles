#!/usr/bin/env bash
# Isolated checks for lib/uki.sh: no sudo, no /etc, no /boot.
set -euo pipefail
cd "$(dirname "$0")/../../.."
source scripts/install/lib/uki.sh

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/conf.d" "$tmp/bin"
cp system/mkinitcpio.conf.d/50-swayfx-resume.conf "$tmp/conf.d/"
MKINITCPIO_CONF="$tmp/mkinitcpio.conf" MKINITCPIO_CONF_D="$tmp/conf.d"

# Effective HOOKS: the drop-in adds resume to busybox, systemd needs nothing.
echo 'HOOKS=(base udev block filesystems fsck)' > "$MKINITCPIO_CONF"
[[ "$(resume_mode)" == busybox ]]
echo 'HOOKS=(base systemd block filesystems)' > "$MKINITCPIO_CONF"
[[ "$(resume_mode)" == systemd ]]
echo 'HOOKS=(base udev systemd block filesystems)' > "$MKINITCPIO_CONF"
if resume_mode; then exit 1; fi
echo 'HOOKS=(base block filesystems)' > "$MKINITCPIO_CONF"
if resume_mode; then exit 1; fi
if MKINITCPIO_CONF="$tmp/missing" resume_mode; then exit 1; fi
echo "resume mode detection passed"

busybox=$'init\nhooks/resume\nusr/lib/systemd/systemd-hibernate-resume'
systemd=$'./init\nusr/lib/systemd/systemd\nusr/lib/systemd/systemd-hibernate-resume
usr/lib/systemd/system-generators/systemd-hibernate-resume-generator
usr/lib/systemd/system/systemd-hibernate-resume.service'
initramfs_listing_can_resume busybox <<<"$busybox"
initramfs_listing_can_resume systemd <<<"$systemd"
# A complete image of the other kind, or one missing any single file, fails.
if initramfs_listing_can_resume systemd <<<"$busybox"; then exit 1; fi
if initramfs_listing_can_resume busybox <<<"$systemd"; then exit 1; fi
for i in 1 2 3; do
    if sed "${i}d" <<<"$busybox" | initramfs_listing_can_resume busybox; then exit 1; fi
done
for i in 1 2 3 4 5; do
    if sed "${i}d" <<<"$systemd" | initramfs_listing_can_resume systemd; then exit 1; fi
done
if initramfs_listing_can_resume busybox <<<"x/hooks/resume"$'\n'"$systemd"; then exit 1; fi
if initramfs_listing_can_resume "" <<<"$busybox"; then exit 1; fi
echo "initramfs listing checks passed"

# uki_can_resume with stubbed tools; sudo must never run for a readable UKI.
printf '#!/bin/sh\ncat "$LISTING"\n' > "$tmp/bin/lsinitcpio"
printf '#!/bin/sh\nexit 0\n' > "$tmp/bin/objcopy"
printf '#!/bin/sh\necho sudo >> "$SUDO_LOG"\nexit 1\n' > "$tmp/bin/sudo"
chmod +x "$tmp/bin"/*
export LISTING="$tmp/listing" SUDO_LOG="$tmp/sudo.log"
rc() { local r=0; PATH="$tmp/bin:$PATH" uki_can_resume "$@" || r=$?; echo "$r"; }
touch "$tmp/uki.efi"
echo "$busybox" > "$LISTING"
[[ "$(rc "$tmp/uki.efi" busybox)" == 0 ]]
[[ "$(rc "$tmp/uki.efi" systemd)" == 1 ]]
rm "$LISTING"                                    # lsinitcpio fails: broken image
[[ "$(rc "$tmp/uki.efi" busybox)" == 2 ]]
[[ "$(rc "" busybox)" == 2 ]]                    # no UKI preset
[[ "$(rc "$tmp/uki.efi" "")" == 2 ]]             # unknown mode
[[ ! -e "$SUDO_LOG" ]]
[[ "$(DRY_RUN=1 rc "$tmp/absent.efi" busybox)" == 2 ]]
[[ ! -e "$SUDO_LOG" ]]
[[ "$(DRY_RUN=0 rc "$tmp/absent.efi" busybox)" == 2 ]]   # missing or inaccessible ESP
[[ -s "$SUDO_LOG" ]]
echo "UKI resume checks passed"

# The M1502YA opt-in runs before the BusyBox drop-in. Never lose storage hooks.
(
    mkdir "$tmp/asus"
    cp system/mkinitcpio.conf.d/{40-swayfx-asus-tpm,50-swayfx-resume}.conf "$tmp/asus/"
    MKINITCPIO_CONF_D="$tmp/asus"
    echo 'HOOKS=(base udev autodetect microcode modconf kms keyboard keymap consolefont block filesystems fsck)' > "$MKINITCPIO_CONF"
    [[ $(resume_mode) == systemd ]]
    echo 'HOOKS=(base udev block encrypt filesystems fsck)' > "$MKINITCPIO_CONF"
    if resume_mode; then exit 1; fi
    if initramfs_listing_can_resume systemd <<<"$systemd"; then exit 1; fi
    asus=$(printf '%s\n' "$systemd" \
        usr/lib/systemd/system-generators/systemd-tpm2-generator \
        usr/lib/systemd/system/tpm2.target \
        usr/lib/udev/rules.d/{60-tpm2-id,99-systemd}.rules \
        usr/lib/systemd/systemd-tpm2-setup \
        usr/lib/systemd/system/{sysinit.target.wants/,}systemd-tpm2-setup-early.service \
        usr/lib/nvpcr/{cryptsetup,hardware,login,verity}.nvpcr)
    initramfs_listing_can_resume systemd <<<"$asus"
    for part in tpm2-generator tpm2.target 60-tpm2-id hardware.nvpcr; do
        if grep -vF "$part" <<<"$asus" | initramfs_listing_can_resume systemd; then exit 1; fi
    done
    echo "ASUS opt-in and incompatible layout checks passed"
)

# Optional: real lsinitcpio output from images built outside this test.
for img in "$@"; do
    [[ -r "$img" ]] || exit 1
    case "$img" in *busybox*) good=busybox bad=systemd ;; *) good=systemd bad=busybox ;; esac
    [[ "$(DRY_RUN=1 uki_can_resume "$img" "$good" && echo 0 || echo $?)" == 0 ]]
    [[ "$(DRY_RUN=1 uki_can_resume "$img" "$bad" && echo 0 || echo $?)" == 1 ]]
    echo "real image $(basename "$img") passed"
done
