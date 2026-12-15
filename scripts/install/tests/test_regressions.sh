#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../../.."
work=$(mktemp -d)
trap 'rm -f "$work/opencode/service.json"; rmdir "$work/opencode" "$work"' EXIT
export XDG_CONFIG_HOME=$work
mkdir "$work/opencode"
service="$work/opencode/service.json"
printf '%s\n' '{"hostname":"127.0.0.1","port":4198}' > "$service"
[[ $(bash scripts/.local/bin/tailscale --opencode-url) == http://127.0.0.1:4198 ]]
for invalid in '{"port":4198,"hostname":"0.0.0.0"}' '{"port":65536,"hostname":"127.0.0.1"}' '{}'; do
    echo "$invalid" > "$service"
    if bash scripts/.local/bin/tailscale --opencode-url 2>/dev/null; then exit 1; fi
done

cliphist() { wc -c; }
export -f cliphist
stored=$(head -c 1048576 /dev/zero | tr '\0' x | bash scripts/.local/bin/swayfx-cliphist-store text)
[[ $stored == 1048576 ]]
echo "OpenCode loopback validation and 1 MiB clipboard passed"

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
