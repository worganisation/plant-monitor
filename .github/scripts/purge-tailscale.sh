#!/bin/sh
set -eu
expected=$1
test "$(hostname -s | tr '[:upper:]' '[:lower:]')" = "$expected"
printf 'Host: %s\n' "$expected"

if systemctl is-active --quiet tailscaled; then
    dependencies=$(systemctl list-dependencies --reverse --plain --no-legend tailscaled.service)
    printf '%s\n' "$dependencies" | awk 'NF && $NF !~ /^(tailscaled[.]service|multi-user[.]target|graphical[.]target)$/ {print "Review dependent unit: " $NF; blockers=1} END {exit blockers}'
fi

set --
for package in tailscale tailscale-archive-keyring; do
    status=$(dpkg-query -W -f='${db:Status-Abbrev}' "$package" 2>/dev/null || :)
    case $status in ii*|rc*) set -- "$@" "$package" ;; esac
done
if [ "$#" -gt 0 ]; then
    plan=$(apt-get -s purge -- "$@")
    printf '%s\n' "$plan" | awk '$1 ~ /^(Remv|Purg)$/ && $2 !~ /^(tailscale|tailscale-archive-keyring)(:[a-z0-9]+)?$/ {print "Unexpected package removal: " $2; blockers=1} END {exit blockers}'
fi

if command -v tailscale >/dev/null && systemctl is-active --quiet tailscaled; then
    tailscale logout || printf 'Tailnet logout failed; verify the admin console separately.\n' >&2
    systemctl stop tailscaled.service
fi
if [ "$#" -gt 0 ]; then
    DEBIAN_FRONTEND=noninteractive apt-get -q -y purge -- "$@"
fi

rm -f -- /etc/default/tailscaled /etc/apt/sources.list.d/tailscale.list /etc/apt/sources.list.d/tailscale.list.save /etc/apt/sources.list.d/tailscale.sources /etc/apt/sources.list.d/tailscale.sources.save /usr/share/keyrings/tailscale-archive-keyring.gpg /etc/apt/keyrings/tailscale-archive-keyring.gpg
rm -rf -- /var/lib/tailscale /etc/systemd/system/tailscaled.service.d
systemctl daemon-reload

hash -r
if command -v tailscale >/dev/null || command -v tailscaled >/dev/null || systemctl is-active --quiet tailscaled; then
    printf 'Tailscale still present or active.\n' >&2
    exit 1
fi
test ! -e /var/lib/tailscale
test ! -e /etc/apt/sources.list.d/tailscale.list
if ip link show tailscale0 >/dev/null 2>&1; then
    printf 'Tailscale interface still present.\n' >&2
    exit 1
fi
printf 'Verified no Tailscale binary, active service, state directory, or interface.\n'
