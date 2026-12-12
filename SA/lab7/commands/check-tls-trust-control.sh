#!/usr/bin/env bash
set -euo pipefail

test "$(hostname -s)" = sa7-workstation
scratch=$(mktemp -d)
pid=
stop_server() {
    if [[ -n "$pid" ]]; then
        kill "$pid" 2>/dev/null || true
        wait "$pid" 2>/dev/null || true
        pid=
    fi
}
trap 'stop_server; rm -rf -- "$scratch"' EXIT

host=matrix-control.lab.local
port=19443
for cert in accepted replacement; do
    openssl req -x509 -newkey rsa:2048 -nodes -days 1 \
        -subj "/CN=$host" -addext "subjectAltName=DNS:$host" \
        -keyout "$scratch/$cert.key" -out "$scratch/$cert.crt" >/dev/null 2>&1
done

for cert in accepted replacement; do
    openssl s_server -quiet -www -accept "127.0.0.1:$port" \
        -key "$scratch/$cert.key" -cert "$scratch/$cert.crt" >"$scratch/server.log" 2>&1 &
    pid=$!
    sleep 1
    kill -0 "$pid"
    printf 'Server certificate: %s; client trust: accepted.crt\n' "$cert"
    status=0
    curl --noproxy '*' -sS --resolve "$host:$port:127.0.0.1" \
        --cacert "$scratch/accepted.crt" -o /dev/null \
        -w 'HTTP %{http_code}; TLS verify: %{ssl_verify_result}\n' \
        "https://$host:$port/" || status=$?
    printf 'curl exit: %s\n' "$status"
    case "$cert" in
        accepted) test "$status" -eq 0 ;;
        replacement) test "$status" -eq 60 ;;
    esac
    stop_server
done
