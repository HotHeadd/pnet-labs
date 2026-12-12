#!/usr/bin/env bash
set -euo pipefail

test "$(hostname -s)" = sa7-workstation
name=matrix.lab.local
peer=$(mktemp)
trap 'rm -f "$peer"' EXIT

openssl s_client -connect "$name:443" -servername "$name" \
    -showcerts -verify_hostname "$name" -verify_return_error \
    </dev/null >"$peer"
openssl x509 -in "$peer" -noout -subject -issuer -dates -ext subjectAltName
grep -E 'Protocol *:|Verify return code:' "$peer"
curl --noproxy '*' -svS -o /dev/null \
    -w 'HTTP %{http_code}; TLS verify: %{ssl_verify_result}\n' \
    "https://$name/.well-known/matrix/client"
