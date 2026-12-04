#!/usr/bin/env bash
set -euo pipefail

test "$(hostname -s)" = sa7-workstation
matrix='https://matrix.lab.local/_matrix/client/v3/login'
oidc='https://sso.lab.local/realms/lab/protocol/openid-connect/auth'
callback='https://matrix.lab.local/_synapse/client/oidc/callback'

printf 'Synapse login flows: '
curl -fsS "$matrix" | jq -cr '[.flows[].type]'

body=$(mktemp)
trap 'rm -f "$body"' EXIT

status=$(curl -sS -o "$body" -w '%{http_code}' \
    -H 'Content-Type: application/json' \
    --data '{"type":"m.login.password","identifier":{"type":"m.id.user","user":"sa7-disabled-test"},"password":"invalid-test-value"}' \
    "$matrix")
printf 'Synapse local password: HTTP %s, %s\n' "$status" "$(jq -r '.errcode' "$body")"
test "$status" = 400 || test "$status" = 403

for path in "$callback" 'https://matrix.lab.local/not-a-callback'; do
    status=$(curl -sS -o "$body" -w '%{http_code}' --get "$oidc" \
        --data-urlencode client_id=synapse \
        --data-urlencode response_type=code \
        --data-urlencode scope=openid \
        --data-urlencode "redirect_uri=$path")
    printf 'Keycloak %s: HTTP %s\n' "${path#https://matrix.lab.local}" "$status"
    if [[ "$path" = "$callback" ]]; then
        test "$status" = 200
        grep -q 'name="username"' "$body"
        printf '  Login form returned\n'
    else
        test "$status" = 400
        grep -q 'Invalid parameter: redirect_uri' "$body"
        printf '  Invalid parameter: redirect_uri\n'
    fi
done
