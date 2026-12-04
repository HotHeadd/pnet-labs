#!/usr/bin/env python3
"""Verify CLI signaling in a short-lived room on the SA7 stand."""
import json
import os
from pathlib import Path
import subprocess


config = json.loads(Path("/etc/sa7-jwt/secrets.json").read_text())
environment = {
    **os.environ,
    "LIVEKIT_API_KEY": config["livekit_key"],
    "LIVEKIT_API_SECRET": config["livekit_secret"],
    "LIVEKIT_LEGACY_AUTH": "1",
}
lk = "/usr/local/bin/lk"
room = "sa7-cli-check"
identity = "cli-check"
subprocess.run([lk, "--version"], check=True)

created = subprocess.run(
    [lk, "--url", "http://127.0.0.1:7880", "room", "create",
     "--empty-timeout", "30", "--departure-timeout", "5", room],
    env=environment, capture_output=True, timeout=10,
)
if created.returncode:
    raise SystemExit(f"Room creation failed (exit {created.returncode})")
print(f"Room created: {room}", flush=True)

joined = subprocess.run(
    ["timeout", "--signal=INT", "--kill-after=3s", "10s",
     lk, "--url", "wss://rtc.lab.local/livekit", "room", "join",
     "--identity", identity, room],
    env=environment, capture_output=True, text=True, timeout=15,
)
output = joined.stdout + joined.stderr
if not any("connected to room" in line.lower() and room in line
           for line in output.splitlines()):
    raise SystemExit(f"Join not confirmed by lk (exit {joined.returncode})")
if joined.returncode not in (0, 124):
    raise SystemExit(f"lk failed (exit {joined.returncode})")
print(f"Verified: {identity} joined {room} through GW 443")
print(f"CLI exit: {joined.returncode} (0 = normal, 124 = timeout sent SIGINT)")
