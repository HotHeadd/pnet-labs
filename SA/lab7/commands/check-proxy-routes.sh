#!/usr/bin/env bash
set -euo pipefail

test "$(hostname -s)" = sa7-workstation
body=$(mktemp)
trap 'rm -f "$body"' EXIT

for path in / /login.jsp; do
    status=$(curl --noproxy '*' -sS -o "$body" -w '%{http_code}' \
        "https://xmpp.lab.local$path")
    printf 'Openfire %s: HTTP %s\n' "$path" "$status"
    test "$status" = 404
done

curl --noproxy '*' -fsS -o "$body" -H 'Content-Type: text/xml' \
    --data '<body rid="1000" to="xmpp.lab.local" xml:lang="en" wait="5" hold="1" ver="1.6" xmlns="http://jabber.org/protocol/httpbind"/>' \
    https://xmpp.lab.local/http-bind/
grep -q '<stream:features' "$body"
printf 'Openfire /http-bind/: HTTP 200, stream features received\n'

python3 - <<'PY'
import socket
import ssl

with socket.create_connection(("xmpp-tcp.lab.local", 443), timeout=5) as conn:
    context = ssl.create_default_context()
    with context.wrap_socket(conn, server_hostname="xmpp-tcp.lab.local") as tls:
        tls.sendall(
            b"<stream:stream to='xmpp.lab.local' version='1.0' "
            b"xmlns='jabber:client' xmlns:stream='http://etherx.jabber.org/streams'>"
        )
        response = b""
        while b"</stream:features>" not in response and len(response) < 8192:
            packet = tls.recv(4096)
            if not packet:
                break
            response += packet
        assert b"</stream:features>" in response
        tls.sendall(b"</stream:stream>")
        print(f"Native XMPP: {tls.version()}, verified certificate, stream features received")
PY

home=$(curl --noproxy '*' -fsS https://matrix.lab.local/.well-known/matrix/client |
    jq -er '."m.homeserver".base_url')
test "$home" = https://matrix.lab.local
printf 'Matrix discovery: %s\n' "$home"

redirect=$(curl --noproxy '*' -fsS -o /dev/null -w '%{http_code} %{redirect_url}' \
    https://rtc.lab.local/)
test "$redirect" = '302 https://rtc.lab.local/livekit/jwt/login'
printf 'RTC redirect: %s\n' "$redirect"
