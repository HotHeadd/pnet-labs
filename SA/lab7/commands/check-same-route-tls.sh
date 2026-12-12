#!/usr/bin/env bash
set -euo pipefail

test "$(hostname -s)" = sa7-gw
scratch=$(mktemp -d)
server_pid=
capture_pid=
cleanup() {
    if [[ -n "$server_pid" ]]; then kill "$server_pid" 2>/dev/null || true; fi
    if [[ -n "$capture_pid" ]]; then kill "$capture_pid" 2>/dev/null || true; fi
    rm -rf -- "$scratch"
}
trap cleanup EXIT

port=18443
name=matrix-control.lab.local
path=/_matrix/client/versions
upstream=http://10.70.20.20:8088
openssl req -x509 -newkey rsa:2048 -nodes -days 1 -sha256 \
    -subj "/CN=$name" -addext "subjectAltName=DNS:$name" \
    -keyout "$scratch/control.key" -out "$scratch/control.crt" \
    >"$scratch/openssl.log" 2>&1

capture_route() {
    local scheme=$1 tls= tcp_decode=http
    local curl_tls=()
    if [[ "$scheme" = https ]]; then
        tls="ssl"
        tcp_decode=tls
        curl_tls=(--cacert "$scratch/control.crt")
    fi

    cat >"$scratch/$scheme.conf" <<EOF
daemon off;
master_process off;
error_log stderr crit;
pid $scratch/$scheme.pid;
events {}
http {
    access_log off;
    server {
        listen 127.0.0.1:$port $tls;
        server_name $name;
        ssl_certificate $scratch/control.crt;
        ssl_certificate_key $scratch/control.key;
        ssl_protocols TLSv1.3;
        location = $path {
            proxy_set_header Host matrix.lab.local;
            proxy_pass $upstream;
        }
    }
}
EOF

    local marker_count frame_count
    nginx -p "$scratch/" -c "$scratch/$scheme.conf" &
    server_pid=$!

    local filter="host 127.0.0.1 and tcp port $port"
    local pcap="$scratch/$scheme.pcapng"
    local keylog="$scratch/unopened"
    printf '\n[%s] %s://%s:%s%s via %s%s\n' "$scheme" "$scheme" "$name" "$port" "$path" "$upstream" "$path"
    printf 'Interface: lo; capture filter: %s\n' "$filter"
    tshark -Q -i lo -f "$filter" -a duration:4 -w "$pcap" 2>"$scratch/tshark-$scheme.log" &
    capture_pid=$!
    sleep 1
    kill -0 "$server_pid"
    SSLKEYLOGFILE= curl -fsS --noproxy '*' --http1.1 \
        --resolve "$name:$port:127.0.0.1" "${curl_tls[@]}" \
        -o "$scratch/$scheme.json" -w 'HTTP status: %{http_code}; TLS verify: %{ssl_verify_result}\n' \
        "$scheme://$name:$port$path"
    wait "$capture_pid"
    capture_pid=
    kill "$server_pid"
    wait "$server_pid" || true
    server_pid=

    frame_count=$(tshark -nr "$pcap" -T fields -e frame.number 2>/dev/null | wc -l)
    test "$frame_count" -ge 10
    marker_count=$(tshark -nr "$pcap" -d "tcp.port==$port,$tcp_decode" \
        -o "tls.keylog_file:$keylog" -Y "http.request.uri == \"$path\"" \
        -T fields -e frame.number 2>/dev/null | wc -l | tr -d ' ')
    printf 'Decoded requests with visible URI: %s\n' "$marker_count"
    tshark -nr "$pcap" -d "tcp.port==$port,$tcp_decode" -o "tls.keylog_file:$keylog" \
        -c 10 -T fields -E separator='|' -e frame.number -e _ws.col.Protocol -e _ws.col.Info 2>/dev/null
    if [[ "$scheme" = http ]]; then
        test "$marker_count" -eq 1
    else
        test "$marker_count" -eq 0
        tshark -nr "$pcap" -d "tcp.port==$port,tls" -Y 'tls.app_data' \
            -T fields -e frame.number 2>/dev/null >"$scratch/tls-records.txt"
        test -s "$scratch/tls-records.txt"
    fi
}

capture_route http
capture_route https
cmp "$scratch/http.json" "$scratch/https.json"
printf '\nResponse bodies are byte-identical:\n'
sha256sum "$scratch/http.json" "$scratch/https.json" | sed "s|$scratch/||"
