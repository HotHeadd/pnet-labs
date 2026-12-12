#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
port=9224
rtc() { python3 tools/run.py rtc "$@"; }
browser() { python3 tools/browser-control.py --port "$port" --match /call/ "$@"; }
navigate() {
    python3 tools/browser-control.py --port "$port" --navigate https://rtc.lab.local/call/rooms/sa7-demo
}
read_stats() {
    browser --js '(async () => {
        const r = window.__lk_room;
        const p = r?.engine?.pcManager?.publisher?._pc;
        const s = p && await p.getStats();
        const t = s && [...s.values()].find(x => x.type === "transport" && x.selectedCandidatePairId);
        const pair = t && s.get(t.selectedCandidatePairId);
        const remote = pair && s.get(pair.remoteCandidateId);
        return {roomState: r?.state ?? "unavailable", ice: p?.iceConnectionState,
            dtls: t?.dtlsState, protocol: remote?.protocol, port: remote?.port,
            rttSeconds: pair?.currentRoundTripTime,
            videoElementsPlaying: [...document.querySelectorAll("video")]
                .filter(v => v.videoWidth && !v.paused).length};
    })()'
}

before=$(read_stats)
printf 'Before blocking UDP:\n%s\n' "$before"
grep -q '"protocol": "udp"' <<<"$before"
browser --js 'window.__lk_room.disconnect().then(() => "disconnected")'
if rtc 'sudo -n nft list table inet sa7_media_audit' >/dev/null 2>&1; then
    printf 'A media audit rule is already active\n' >&2
    exit 1
fi

rollback() {
    rtc 'sudo -n nft delete table inet sa7_media_audit 2>/dev/null || true
sudo -n systemctl stop sa7-audit-udp-rollback.timer 2>/dev/null || true'
}
trap rollback EXIT

rtc 'sudo -n systemd-run --on-active=120s --unit=sa7-audit-udp-rollback /usr/sbin/nft delete table inet sa7_media_audit
printf "%s\n" "table inet sa7_media_audit {" "chain input {" "type filter hook input priority -5;" "ip saddr 192.168.15.244 udp dport 50000-60000 counter drop" "}" "}" | sudo -n nft -f -'
printf '\nDuring UDP block:\n'
navigate
sleep 3
browser --click-text 'Join Room'
sleep 9
read_stats
rtc 'sudo -n nft list table inet sa7_media_audit'
rollback
trap - EXIT

printf '\nAfter restoring UDP:\n'
navigate
sleep 3
browser --click-text 'Join Room'
sleep 8
read_stats
