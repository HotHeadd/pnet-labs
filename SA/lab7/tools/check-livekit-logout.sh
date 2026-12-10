#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
browser() { python3 tools/browser-control.py --port 9222 "$@"; }
holder=sa7-audit-token-holder
logout=sa7-audit-logout
url=https://rtc.lab.local/call/rooms

browser --new-tab "$url/$holder"
browser --new-tab "$url/$logout"
sleep 3

before=$(browser --match "/call/rooms/$holder" --js '(async () => {
    const r = await fetch("/livekit/jwt/connection-details?roomName=sa7-demo");
    if (!r.ok) return {issue: r.status};
    window.__sa7AuditToken = (await r.json()).participantToken;
    const v = await fetch("/livekit/rtc/validate", {cache: "no-store",
        headers: {Authorization: `Bearer ${window.__sa7AuditToken}`}});
    return {issue: r.status, beforeLogout: v.status, requestId: r.headers.get("X-Request-ID")};
})()')
printf '%s\n' "$before"
grep -q '"beforeLogout": 200' <<<"$before"

browser --match "/call/rooms/$logout" --js '(() => {
    const form = document.createElement("form");
    form.method = "POST";
    form.action = "/livekit/jwt/logout";
    document.body.append(form);
    setTimeout(() => form.submit(), 0);
    return "OIDC logout started";
})()'

check_state() {
    browser --match "/call/rooms/$holder" --js '(async () => {
        const token = window.__sa7AuditToken;
        if (!token) return {tokenRetained: false};
        const session = await fetch("/livekit/jwt/session");
        const claims = JSON.parse(atob(token.split(".")[1].replaceAll("-", "+").replaceAll("_", "/")));
        const validation = await fetch("/livekit/rtc/validate", {cache: "no-store",
            headers: {Authorization: `Bearer ${token}`}});
        if (validation.status === 401) delete window.__sa7AuditToken;
        return {ssoSession: session.status, tokenValidation: validation.status,
            nowMinusExp: Math.floor(Date.now() / 1000) - claims.exp};
    })()'
}

sleep 5
after=$(check_state)
printf 'After logout, before JWT expiry: %s\n' "$after"
grep -q '"ssoSession": 401, "tokenValidation": 200,' <<<"$after"
sleep 122
grace=$(check_state)
printf 'After exp, within LiveKit leeway: %s\n' "$grace"
grep -q '"ssoSession": 401, "tokenValidation": 200,' <<<"$grace"
sleep 60
expired=$(check_state)
printf 'After exp and LiveKit leeway: %s\n' "$expired"
grep -q '"ssoSession": 401, "tokenValidation": 401' <<<"$expired"
