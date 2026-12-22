#!/usr/bin/env bash
# expiry-sweep.sh — pre-emptive expiry report for the estate's public surface.
#
# For every domain it reports days-to-expiry of the TLS certificate seen at
# two places: the Cloudflare edge (what the world talks to) and the NAS
# origin (what traefik actually serves, checked by SNI against the LAN IP).
# It also lists local SSH public keys with their age.
#
# Exit: 0 all clear, 1 something expires within WARN_DAYS, 2 something has
#       already expired. Domains that do not answer report "-".
#
# Env: DOMAINS (space-separated), ORIGIN, WARN_DAYS, TIMEOUT
set -u

DOMAINS="${DOMAINS:-ssh.wyattau.com git.wyattau.com auth.wyattau.com forgejo.wyattau.com grafana.wyattau.com prometheus.wyattau.com kuma.wyattau.com headscale.wyattau.com ocis.wyattau.com matrix.wyattau.com element.wyattau.com rss.wyattau.com photos.wyattau.com collabora.wyattau.com homepage.wyattau.com wyattau.com}"
ORIGIN="${ORIGIN:-192.168.0.110}"
WARN_DAYS="${WARN_DAYS:-21}"
TIMEOUT="${TIMEOUT:-6}"

# Days until the certificate served by host:443 for SNI sni expires.
cert_days() {
    local host=$1 sni=$2 end epoch now
    end=$(timeout "$TIMEOUT" openssl s_client -connect "$host:443" -servername "$sni" </dev/null 2>/dev/null \
        | openssl x509 -noout -enddate 2>/dev/null | cut -d= -f2)
    [ -n "$end" ] || return 1
    epoch=$(date -d "$end" +%s 2>/dev/null) || return 1
    now=$(date +%s)
    echo $(( (epoch - now) / 86400 ))
}

printf '%-32s %8s %8s\n' domain edge origin
fail=0
for d in $DOMAINS; do
    edge=$(cert_days "$d" "$d" || echo "-")
    origin=$(cert_days "$ORIGIN" "$d" || echo "-")
    printf '%-32s %8s %8s\n' "$d" "$edge" "$origin"
    for days in "$edge" "$origin"; do
        [ "$days" = "-" ] && continue
        if [ "$days" -le 0 ]; then
            fail=2
        elif [ "$days" -lt "$WARN_DAYS" ] && [ "$fail" -lt 2 ]; then
            fail=1
        fi
    done
done

echo
echo "SSH public keys:"
now=$(date +%s)
for pub in "$HOME"/.ssh/*.pub; do
    [ -e "$pub" ] || continue
    fp=$(ssh-keygen -lf "$pub" 2>/dev/null | awk '{print $2}') || continue
    age=$(( (now - $(stat -c %Y "$pub")) / 86400 ))
    printf '  %-44s %5sd  %s\n' "$(basename "$pub")" "$age" "$fp"
done

exit "$fail"
