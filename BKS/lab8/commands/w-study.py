#!/usr/bin/env python3
"""SOC8 §3.6: чувствительность связывания A-B-C к окну W (W и 2W) на размеченных наборах.

Наборы строятся из реального положительного опыта (stage3-positive.jsonl):
  set1: тройка клиента 10.81.0.30 + независимая цепочка второго клиента (10.81.0.99,
        тот же агент), у которой C наступает через B2+130 с (вне W, внутри 2W);
  set2: set1 + повторный стартовый запрос A того же клиента (несколько кандидатов A).

Для каждого набора и каждого W из {W, 2W} программа связывает оповещения по правилу
таблицы 4 методички и печатает: верные связи, ложные связи, пропущенные размеченные
цепочки. usage: w-study.py POSITIVE_JSONL W
"""
import json
import sys
from datetime import datetime, timezone
from pathlib import Path

SOURCE = Path(sys.argv[1])
W0 = int(sys.argv[2]) if len(sys.argv) > 2 else 120
SLICE_FROM = sys.argv[3] if len(sys.argv) > 3 else None
SLICE_TO = sys.argv[4] if len(sys.argv) > 4 else None
OUT = SOURCE.parent

T, W_LABEL = 75, "W"
CLIENT1, CLIENT2 = "10.81.0.30", "10.81.0.99"
MISSING = object()


def ts(v):
    return datetime.fromisoformat(v.replace("Z", "+00:00")).astimezone(timezone.utc).timestamp()


def clone(e, new_id, delta_s=0.0, srcip=None):
    row = json.loads(json.dumps(e))
    row["id"] = new_id
    row["timestamp"] = datetime.fromtimestamp(
        ts(e["timestamp"]) + delta_s, timezone.utc).strftime("%Y-%m-%dT%H:%M:%S.%f")[:-3] + "+0000"
    if srcip:
        row.setdefault("data", {})["srcip"] = srcip
        if row.get("full_log", "").startswith("SOC8"):
            row["full_log"] = row["full_log"].replace(CLIENT1, srcip)
    return row


def link(rows, w):
    """Связывание по таблице 4: A(100813,start) -> B(100811, same srcip, <=T) -> C(FIM, same agent, <=W)."""
    a_pool = [r for r in rows if r["rule"]["id"] == "100813"
              and r.get("data", {}).get("url") == "/soc8/start"]
    triples = []
    for b in (r for r in rows if r["rule"]["id"] == "100811"):
        cands = [a for a in a_pool if a["agent"]["id"] == b["agent"]["id"]
                 and a.get("data", {}).get("srcip") == b.get("data", {}).get("srcip")
                 and 0 <= ts(b["timestamp"]) - ts(a["timestamp"]) <= T]
        if not cands:
            continue
        a = min(cands, key=lambda e: abs(ts(b["timestamp"]) - ts(e["timestamp"])))
        for c in rows:
            if (c["rule"]["id"] == "550" and c["agent"]["id"] == b["agent"]["id"]
                    and c.get("syscheck", {}).get("path") == "/opt/soc8/policy.conf"
                    and 0 <= ts(c["timestamp"]) - ts(b["timestamp"]) <= w):
                triples.append((a["id"], b["id"], c["id"], len(cands)))
    return triples


rows = [json.loads(line) for line in SOURCE.read_text().splitlines() if line.strip()]
if SLICE_FROM:
    rows = [r for r in rows if SLICE_FROM <= r["timestamp"][11:19] < SLICE_TO]
a = next(r for r in rows if r["rule"]["id"] == "100813")
b = next(r for r in rows if r["rule"]["id"] == "100811")
c = next(r for r in rows if r["rule"]["id"] == "550")
true_ids = {(a["id"], b["id"], c["id"])}

# второй клиент: своя цепочка, C2 за пределами W, но внутри 2W
a2 = clone(a, "2000000001.0000001", 30, srcip=CLIENT2)
b2 = clone(b, "2000000002.0000002", 30, srcip=CLIENT2)
c2 = clone(c, "2000000003.0000003", 160)
set1 = rows + [a2, b2, c2]
# несколько кандидатов A: повторный стартовый запрос клиента 1
set2 = set1 + [clone(a, "2000000004.0000004", 10)]

label_true = {(a["id"], b["id"], c["id"]), (a2["id"], b2["id"], c2["id"])}
print(f"наборы: {OUT}/stage36-set1.jsonl, {OUT}/stage36-set2.jsonl; W={W0}, 2W={2*W0}")
for name, data in (("set1", set1), ("set2", set2)):
    path = OUT / f"stage36-{name}.jsonl"
    path.write_text("".join(json.dumps(r) + "\n" for r in data))
    for w, tag in ((W0, "W"), (2 * W0, "2W")):
        triples = link(data, w)
        got = {(x, y, z) for x, y, z, _ in triples}
        true = len(got & label_true)
        false = len(got - label_true)
        missed_b = 1 if not any(y == b2["id"] for _, y, _, _ in triples) else 0
        cand = max((n for _, _, _, n in triples), default=0)
        print(f"{name} {tag}={w}: верных={true} ложных={false} пропущено цепочек={missed_b}"
              f" max_кандидатов_A={cand} файл={path.name}")
