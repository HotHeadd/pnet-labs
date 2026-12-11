#!/usr/bin/env python3
"""Count sensitive field markers without printing original records."""
import re
import sys

patterns = {
    "callback_query": r"(?i)(?:\?|&)(?:code|state|session_state)=",
    "credentials": r"(?i)\b(?:client_secret|password|access_token|refresh_token|id_token|logout_token)[\"']?\s*[:=]\s*[\"']?[^\s,}\"]+",
    "bearer_or_jwt": r"(?i)\bbearer\s+\S+|\beyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+",
    "email_like": r"\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}\b",
}
compiled = {name: re.compile(source) for name, source in patterns.items()}
counts = dict.fromkeys(patterns, 0)
total = 0

for line in sys.stdin:
    if line.strip():
        total += 1
        for name, pattern in compiled.items():
            counts[name] += bool(pattern.search(line))

print("records:", total, *(f"{name}={count}" for name, count in counts.items()))
