#!/usr/bin/env bash
set -euo pipefail

local_port=45987
case "$(hostname -s)" in
    sa7-gw)
        interface=ens4
        url='http://10.70.20.20:8088/_matrix/client/versions'
        filter='host 10.70.20.20 and tcp port 8088'
        curl_options=(-H 'Host: matrix.lab.local')
        decode=(-d tcp.port==8088,http)
        ;;
    sa7-workstation)
        interface=ens3
        url='https://matrix.lab.local/_matrix/client/versions'
        filter='host 192.168.15.241 and tcp port 443'
        curl_options=()
        decode=()
        ;;
    *) exit 2 ;;
esac
filter="$filter and tcp port $local_port"

capture=$(mktemp --suffix=.pcapng)
trap 'rm -f "$capture"' EXIT
printf 'Interface: %s\nFilter: %s\nURL: %s\n' "$interface" "$filter" "$url"
tshark -Q -i "$interface" -f "$filter" -a duration:5 -w "$capture" &
capture_pid=$!
sleep 1
curl -fsS --noproxy '*' --local-port "$local_port" "${curl_options[@]}" \
    -o /dev/null -w 'HTTP %{http_code}\n' "$url"
wait "$capture_pid"
tshark -nr "$capture" "${decode[@]}" -c 10 -T fields \
    -E separator='|' -e frame.number -e _ws.col.Protocol -e _ws.col.Info
