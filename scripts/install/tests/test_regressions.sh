#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../../.."
mock_tailscale() {
    case "$*" in
        'status --json') echo '{"BackendState":"Running"}' ;;
        'debug prefs') echo '{"OperatorUser":"joel"}' ;;
        'set --ssh') echo "$*"; [[ ${FAIL_SSH:-0} == 0 ]] ;;
        *) echo "$*" ;;
    esac
}
export -f mock_tailscale
wrapper=$(sed 's|^TAILSCALE=/usr/bin/tailscale$|TAILSCALE=mock_tailscale|' scripts/.local/bin/tailscale)
[[ $wrapper == *TAILSCALE=mock_tailscale* && $wrapper != */usr/bin/tailscale* ]]
[[ $(XDG_CONFIG_HOME=/nonexistent bash -c "$wrapper" tailscale up) == $'up\nset --ssh' ]]
[[ $(XDG_CONFIG_HOME=/nonexistent bash -c "$wrapper" tailscale down) == $'set --ssh=false\ndown' ]]
if output=$(FAIL_SSH=1 bash -c "$wrapper" tailscale up); then exit 1; fi
[[ $output == $'up\nset --ssh\ndown' ]]
echo "SSH-only Tailscale lifecycle passed"

(
    # The image branch uses exec, so mock the binary, not a shell function.
    tmp=$(mktemp -d)
    trap 'rm -f "$tmp/cliphist"; rmdir "$tmp"' EXIT
    printf '#!/bin/sh\nwc -c\n' > "$tmp/cliphist"
    chmod +x "$tmp/cliphist"
    export PATH="$tmp:$PATH" CLIPBOARD_STATE=data
    store=scripts/.local/bin/swayfx-cliphist-store
    for type in text image; do
        stored=$(printf 'fake-data' | CLIPBOARD_STATE=sensitive bash "$store" "$type")
        [[ -z $stored ]]
        stored=$(printf 'fake-data' | bash "$store" "$type")
        [[ $stored == 9 ]]
    done
    stored=$(head -c 1048576 /dev/zero | tr '\0' x | bash "$store" text)
    [[ $stored == 1048576 ]]
    echo "Clipboard sensitive text/image, normal copies and 1 MiB passed"
)

# Exercise the host script with simulated time, network and privileged operations.
dns_test() (
    attempts=0 linked=no restored=no
    sudo() {
        case "$1" in
            mktemp) echo /mock ;;
            ln) linked=yes ;;
            cp) if [[ $2 == -a && $3 == --remove-destination ]]; then restored=yes; fi ;;
            systemctl) : ;;
            *) return 1 ;;
        esac
    }
    readlink() { if [[ $linked == yes ]]; then echo /run/systemd/resolve/stub-resolv.conf; else echo /etc/resolv.conf; fi; }
    resolvectl() { echo 'resolv.conf mode: stub'; }
    sleep() { SECONDS=$((SECONDS + 1)); }
    timeout() { (( ++attempts >= ready )); }
    trap '[[ $restored == "$expected" && $attempts -gt 1 ]] || exit 99' EXIT
    source scripts/install/reconcile-host.sh --dns-only
)
ready=6 expected=no dns_test
rc=0
ready=100 expected=yes dns_test 2>/dev/null || rc=$?
[[ $rc == 1 ]]
echo "Delayed Wi-Fi and DNS rollback passed"
