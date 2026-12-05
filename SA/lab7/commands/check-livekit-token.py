#!/usr/bin/env python3
"""Verify LiveKit token validation from RTC without printing JWTs or keys."""
from datetime import timedelta
import base64
import json
import os
from pathlib import Path
import urllib.error
import urllib.request

from livekit import api


RTC_URL = "https://rtc.lab.local/livekit/rtc"
config = json.loads(Path("/etc/sa7-jwt/secrets.json").read_text())


def make_token(ttl):
    return (
        api.AccessToken(config["livekit_key"], config["livekit_secret"])
        .with_identity("sa7-token-check")
        .with_grants(api.VideoGrants(room_join=True, room="sa7-demo"))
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


expired = make_token(timedelta(minutes=-5))
results = [
    check("Valid signed token", 200, make_token(timedelta(seconds=120))),
    check("No token", 401),
    check("Expired signed token", 401, expired),
    check("WebSocket without token", 401, signal=True),
    check("WebSocket with expired token", 401, expired, signal=True),
]
raise SystemExit(0 if all(results) else 1)
