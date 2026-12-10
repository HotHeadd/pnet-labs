#!/usr/bin/env bash
set -euo pipefail

test "$(hostname -s)" = sa7-workstation
sudo -n nmap -sT -sU -Pn -n \
    -p T:22,80,443,3000,5222,5223,5269,5280,5432,7880,7881,8008,8080,8088,9090,U:443,3478,50000,55000,60000 \
    192.168.15.241 192.168.15.242 192.168.15.243
