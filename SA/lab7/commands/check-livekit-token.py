#!/usr/bin/env python3
"""Verify LiveKit token validation from RTC without printing JWTs or keys."""
from datetime import timedelta
import base64
import json
import os
from pathlib import Path
import secrets
import urllib.error
import urllib.request

from livekit import api


RTC_URL = "https://rtc.lab.local/livekit/rtc"
config = json.loads(Path("/etc/sa7-jwt/secrets.json").read_text())


def make_token(ttl, *, secret=None, join=True):
    return (
        api.AccessToken(config["livekit_key"], secret or config["livekit_secret"])
        .with_identity("sa7-token-check")
        .with_grants(api.VideoGrants(
            room_join=join, room="sa7-demo", can_publish=False,
            can_subscribe=True, can_publish_data=False,
        ))
        .with_ttl(ttl)
        .to_jwt()
    )


def check(label, expected, token=None, *, signal=False):
    headers = {"Authorization": f"Bearer {token}"} if token else {}
    if signal:
        headers.update({
            "Connection": "Upgrade",
            "Upgrade": "websocket",
            "Sec-WebSocket-Version": "13",
            "Sec-WebSocket-Key": base64.b64encode(os.urandom(16)).decode("ascii"),
        })
    url = RTC_URL if signal else RTC_URL + "/validate"
    request = urllib.request.Request(url, headers=headers)
    try:
        with urllib.request.urlopen(request, timeout=5) as response:
            status = response.status
    except urllib.error.HTTPError as error:
        status = error.code
    print(f"{label}: HTTP {status} (expected {expected})")
    return status == expected


def check_room_scope():
    test_room = "sa7-token-scope-" + secrets.token_hex(4)
    control_url = "http://127.0.0.1:7880/twirp/livekit.RoomService/"

    def room_request(operation, body, grants):
        authorization = (
            api.AccessToken(config["livekit_key"], config["livekit_secret"])
            .with_identity("sa7-room-scope-check")
            .with_ttl(timedelta(seconds=30))
            .with_grants(grants)
            .to_jwt()
        )
        request = urllib.request.Request(
            control_url + operation,
            data=json.dumps(body).encode(),
            headers={"Authorization": f"Bearer {authorization}", "Content-Type": "application/json"},
        )
        try:
            with urllib.request.urlopen(request, timeout=5) as response:
                return response.status
        except urllib.error.HTTPError as error:
            return error.code

    if room_request(
        "CreateRoom", {"name": test_room, "empty_timeout": 20},
        api.VideoGrants(room_create=True),
    ) != 200:
        raise RuntimeError("Could not create temporary room for scope check")
    granted = room_request(
        "ListParticipants", {"room": test_room},
        api.VideoGrants(room_admin=True, room=test_room),
    )
    wrong = room_request(
        "ListParticipants", {"room": test_room},
        api.VideoGrants(room_admin=True, room="sa7-other-room"),
    )
    print(f"Read participants in correct room: HTTP {granted}")
    print(f"Read participants with token for wrong room: HTTP {wrong}")
    return granted == 200 and wrong in (401, 403)


ttl = timedelta(seconds=120)
valid = make_token(ttl)
payload = valid.split(".")[1]
claims = json.loads(base64.urlsafe_b64decode(payload + "=" * (-len(payload) % 4)))
print(json.dumps({
    "nbf": claims["nbf"],
    "exp": claims["exp"],
    "ttl_seconds": claims["exp"] - claims["nbf"],
    "issuer_matches_configured_key_id": claims["iss"] == config["livekit_key"],
    "sub": claims["sub"],
    "video": claims["video"],
}, sort_keys=True))

expired = make_token(timedelta(minutes=-5))
results = [
    check("Valid signed token", 200, valid),
    check("No token", 401),
    check("Expired signed token", 401, expired),
    check("Incorrect signature", 401, make_token(ttl, secret=secrets.token_urlsafe(32))),
    check("No roomJoin permission", 401, make_token(ttl, join=False), signal=True),
    check("WebSocket with roomJoin", 101, valid, signal=True),
    check("WebSocket without token", 401, signal=True),
    check("WebSocket with expired token", 401, expired, signal=True),
    check_room_scope(),
]
raise SystemExit(0 if all(results) else 1)
