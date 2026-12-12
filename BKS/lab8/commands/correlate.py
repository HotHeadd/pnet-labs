#!/usr/bin/env python3
"""SOC8: выделение троек оповещений A, B, C из выгрузки alerts.json (jsonl) по табл. 4 методички.

A: rule.id=100813, data.url=/soc8/start
B: rule.id=100811, тот же agent.id и srcip, что у A, 0 <= tB - tA <= T
C: syscheck.event=modified, syscheck.path=/opt/soc8/policy.conf,
   тот же agent.id, что у B, 0 <= tC - tB <= W
При нескольких кандидатах A выбирается ближайший по времени к B (число кандидатов печатается).

usage: correlate.py events.jsonl [T] [W]
"""
import json, sys
from datetime import datetime, timezone

T = int(sys.argv[2]) if len(sys.argv) > 2 else 75
W = int(sys.argv[3]) if len(sys.argv) > 3 else 120
PATH = sys.argv[1]

def ts(v):
    return datetime.fromisoformat(v.replace("Z", "+00:00").replace("+0000", "+00:00")).astimezone(timezone.utc)

events = [json.loads(l) for l in open(PATH) if l.strip()]

A = [e for e in events if e.get("rule", {}).get("id") == "100813"
     and e.get("data", {}).get("url") == "/soc8/start"]
B = [e for e in events if e.get("rule", {}).get("id") == "100811"]
C = [e for e in events if e.get("syscheck", {}).get("event") == "modified"
     and e.get("syscheck", {}).get("path") == "/opt/soc8/policy.conf"]

triples = []
for b in B:
    cand = [a for a in A
            if a["agent"]["id"] == b["agent"]["id"]
            and a.get("data", {}).get("srcip") == b.get("data", {}).get("srcip")
            and 0 <= (ts(b["timestamp"]) - ts(a["timestamp"])).total_seconds() <= T]
    if not cand:
        continue
    a = min(cand, key=lambda e: abs((ts(b["timestamp"]) - ts(e["timestamp"])).total_seconds()))
    cands_c = [c for c in C
               if c["agent"]["id"] == b["agent"]["id"]
               and 0 <= (ts(c["timestamp"]) - ts(b["timestamp"])).total_seconds() <= W]
    for c in cands_c:
        triples.append((a, b, c, len(cand)))

if not triples:
    print("тройка не найдена")
else:
    for a, b, c, n in triples:
        print(f"A id={a['id']} t={a['timestamp']} agent={a['agent']['name']} srcip={a['data']['srcip']}")
        print(f"B id={b['id']} t={b['timestamp']} rule=100811 (кандидатов A: {n})")
        print(f"C id={c['id']} t={c['timestamp']} path={c['syscheck']['path']}")
        print(f"  tB-tA={(ts(b['timestamp']) - ts(a['timestamp'])).total_seconds():.3f}s,"
              f" tC-tB={(ts(c['timestamp']) - ts(b['timestamp'])).total_seconds():.3f}s")
