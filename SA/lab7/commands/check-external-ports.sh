#!/usr/bin/env bash
set -euo pipefail

test "$(hostname -s)" = sa7-workstation
nmap -n -Pn -sT -p 80,443,5222,5269,5280,8088 192.168.15.241
nmap -n -Pn -sT -p 5222,5223,5269,5280,5432,8008,8080,8088 192.168.15.242
nmap -n -Pn -sT -p 3000,7880,7881,8080 192.168.15.243

curl -sS --noproxy '*' -o /dev/null \
    -w 'GW HTTP redirect: %{http_code} -> %{redirect_url}\n' 'http://matrix.lab.local/'
curl -fsS --noproxy '*' -o /dev/null \
    -w 'Matrix HTTPS: %{http_code}; TLS verify: %{ssl_verify_result}\n' \
    'https://matrix.lab.local/_matrix/client/versions'
